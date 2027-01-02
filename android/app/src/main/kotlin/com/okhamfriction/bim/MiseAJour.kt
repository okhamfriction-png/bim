package com.okhamfriction.bim

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import kotlin.concurrent.thread

/**
 * Bim se met à jour toute seule. L'appli (lib/mise_a_jour.dart) repère la nouvelle version ; ici, la notification, le
 * téléchargement et la pose. L'APK va droit du réseau à Android, jamais dans un fichier, et n'est posé que si son
 * empreinte est celle annoncée ; Android refuse de son côté tout ce qui n'a pas la signature de Bim.
 * La première fois, le téléphone demande son accord ; ensuite, à partir d'Android 12, un appui suffit.
 */
object MiseAJour {
    private const val CANAL = "versions"
    private const val ID = 2 // sans étiquette : Alertes ne range que les siennes
    private const val VOULUE = "voulue"
    const val ETAT = "com.okhamfriction.bim.MAJ"

    private val fil = Handler(Looper.getMainLooper())
    private var appli: MethodChannel? = null // l'écran ouvert, à tenir au courant
    @Volatile private var enCours = false
    @Volatile private var session = -1 // la pose en cours : la réponse d'une ancienne ne compte plus

    private fun notifs(c: Context) = c.getSystemService(NotificationManager::class.java)
    private fun memoire(c: Context) = c.getSharedPreferences("versions", Context.MODE_PRIVATE)

    fun version(c: Context): String = c.packageManager.getPackageInfo(c.packageName, 0).versionName ?: ""

    /** Répond à l'appli. [activite] : null quand elle tourne sans écran (Rafraichir). */
    fun brancher(m: BinaryMessenger, c: Context, activite: MainActivity?) {
        val canal = MethodChannel(m, "bim/version")
        if (activite != null) appli = canal
        canal.setMethodCallHandler { call, result ->
            when (call.method) {
                "installee" -> result.success(version(c))
                "prevenir" -> {
                    prevenir(c, "Bim ${call.argument<String>("version")} est prête", call.argument<String>("quoi") ?: "")
                    result.success(null)
                }
                "permis" -> result.success(permis(c))
                "autoriser" -> {
                    activite?.let { autoriser(it) }
                    result.success(null)
                }
                "installer" -> {
                    result.success(null)
                    installer(c, call.argument<String>("version")!!, call.argument<String>("url")!!, call.argument<String>("sha")!!)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun debrancher() {
        appli = null
    }

    private fun dire(quoi: String, valeur: Any? = null) = fil.post { appli?.invokeMethod(quoi, valeur) }

    // ---- Prévenir ----

    /** Une petite notification, sans bruit : rien ne presse. Une seule à la fois. */
    private fun prevenir(c: Context, titre: String, texte: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val n = notifs(c)
        n.createNotificationChannel(NotificationChannel(CANAL, "Nouvelles versions", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Quand Bim peut se mettre à jour."
            setSound(null, null)
            setShowBadge(false)
        })
        val ouvrir = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        n.notify(
            ID, Notification.Builder(c, CANAL)
                .setSmallIcon(R.drawable.ic_notif)
                .setColor(0xFFE2B33C.toInt())
                .setContentTitle(titre)
                .setContentText(texte)
                .setStyle(Notification.BigTextStyle().bigText(texte))
                .setContentIntent(ouvrir)
                .setAutoCancel(true)
                .build()
        )
    }

    /** L'appli est à l'écran : elle le dit elle-même. */
    fun vue(c: Context) = notifs(c).cancel(ID)

    /** La nouvelle version vient d'être posée. Android l'a fermée pour ça, et ne la laisse pas se rouvrir seule. */
    fun posee(c: Context) {
        vue(c)
        if (memoire(c).getString(VOULUE, null) == null) return // posée à la main
        memoire(c).edit().remove(VOULUE).apply()
        prevenir(c, "Bim est à jour", "Version ${version(c).removeSuffix(".0")} · appuie pour la rouvrir")
    }

    // ---- Poser ----

    private fun permis(c: Context) = Build.VERSION.SDK_INT < Build.VERSION_CODES.O || c.packageManager.canRequestPackageInstalls()

    private fun autoriser(a: MainActivity) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        for (u in listOf(Uri.parse("package:${a.packageName}"), null)) try {
            return a.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).setData(u))
        } catch (e: Exception) {
            continue
        }
    }

    private fun installer(c: Context, version: String, url: String, sha: String) {
        if (enCours) return
        enCours = true
        thread {
            val pose = c.packageManager.packageInstaller
            var id = -1
            try {
                for (s in pose.mySessions) pose.abandonSession(s.sessionId) // un essai resté en plan
                val p = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                p.setAppPackageName(c.packageName)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    p.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                }
                id = pose.createSession(p)
                session = id
                pose.openSession(id).use { s ->
                    telecharger(s, url, sha)
                    dire("pose")
                    memoire(c).edit().putString(VOULUE, version).commit()
                    val suite = PendingIntent.getBroadcast(
                        c, id, Intent(c, MiseAJourReceiver::class.java).setAction(ETAT),
                        // Android y écrit sa réponse : il faut qu'elle soit modifiable.
                        PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                    )
                    s.commit(suite.intentSender)
                }
            } catch (e: Exception) {
                if (id >= 0) try {
                    pose.abandonSession(id)
                } catch (x: Exception) {
                    // Déjà refermée.
                }
                rate(c, if (e is Abime) "abime" else "reseau")
            }
        }
    }

    private class Abime : Exception()

    private fun telecharger(s: PackageInstaller.Session, url: String, sha: String) {
        val l = URL(url).openConnection() as HttpURLConnection
        l.connectTimeout = 20_000
        l.readTimeout = 30_000
        try {
            if (l.responseCode != 200) throw java.io.IOException("${l.responseCode}")
            val taille = l.contentLengthLong
            val empreinte = MessageDigest.getInstance("SHA-256")
            var lu = 0L
            var dit = -1
            l.inputStream.use { e ->
                s.openWrite("bim.apk", 0, taille).use { o ->
                    val b = ByteArray(128 * 1024)
                    while (true) {
                        val n = e.read(b)
                        if (n < 0) break
                        o.write(b, 0, n)
                        empreinte.update(b, 0, n)
                        lu += n
                        val pct = if (taille > 0) (lu * 100 / taille).toInt() else 0
                        if (pct != dit) {
                            dit = pct
                            dire("avance", pct)
                        }
                    }
                    s.fsync(o)
                }
            }
            if (empreinte.digest().joinToString("") { "%02x".format(it) } != sha) throw Abime()
        } finally {
            l.disconnect()
        }
    }

    private fun rate(c: Context, pourquoi: String) {
        enCours = false
        memoire(c).edit().remove(VOULUE).apply()
        dire("rate", pourquoi)
    }

    /** Ce qu'Android répond une fois l'APK reçu. Réussi, il a déjà fermé cette version : rien à faire ici. */
    fun reponse(c: Context, i: Intent) {
        if (i.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != session) return
        when (i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val ecran = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return rate(c, "refuse")
                try {
                    c.startActivity(ecran.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    enCours = false // à lui de répondre ; s'il passe à autre chose, il peut recommencer
                    dire("confirmer")
                } catch (e: Exception) {
                    rate(c, "refuse")
                }
            }
            PackageInstaller.STATUS_SUCCESS -> enCours = false
            PackageInstaller.STATUS_FAILURE_ABORTED -> rate(c, "annule")
            PackageInstaller.STATUS_FAILURE_STORAGE -> rate(c, "place")
            else -> rate(c, "refuse")
        }
    }
}

class MiseAJourReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == MiseAJour.ETAT) MiseAJour.reponse(context, intent)
    }
}
