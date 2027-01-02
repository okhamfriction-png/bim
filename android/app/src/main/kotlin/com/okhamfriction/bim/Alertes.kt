package com.okhamfriction.bim

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import org.json.JSONArray

/**
 * Prévient à l'heure de chaque ligne de la journée, au moment de la faire, appli fermée. Le plan des jours à venir
 * est écrit par l'appli sous la clé « alertes » (lib/alertes.dart) ; une seule alarme est posée à la fois, sur la
 * prochaine heure, et chacune pose la suivante.
 * La notification se voit toujours : en grand sur l'écran, écran rallumé, et à travers « Ne pas déranger » et les
 * modes du téléphone une fois l'accès donné. En silencieux, elle ne fait pas de bruit. Elle reste jusqu'à la tâche
 * suivante, ou jusqu'à ce qu'on la balaie, ou que la tâche soit faite.
 */
object Alertes {
    private const val CANAL = "heure"
    private const val ID = 1
    private const val ALLUME = 8_000L
    const val ESSAI = "com.okhamfriction.bim.ESSAI"

    /** `fin` : 0, elle reste jusqu'à ce qu'on la balaie. */
    private class Alerte(val cle: String, val debut: Long, val fin: Long, val nom: String, val detail: String, val sujet: String)

    private fun notifs(c: Context) = c.getSystemService(NotificationManager::class.java)
    private fun memoire(c: Context) = c.getSharedPreferences("alertes", Context.MODE_PRIVATE)

    private fun plan(c: Context): List<Alerte> = try {
        val l = JSONArray(c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).getString("flutter.alertes", "[]"))
        (0 until l.length()).map { l.getJSONObject(it) }.map {
            Alerte(it.getString("k"), it.getLong("h"), it.optLong("f"), it.getString("t"), it.optString("d"), it.optString("i"))
        }
    } catch (e: Exception) {
        emptyList()
    }

    /** L'appli peut-elle prévenir, et même en « Ne pas déranger » ? */
    fun etat(c: Context): Map<String, Boolean> {
        val n = notifs(c)
        return mapOf("notifs" to (Build.VERSION.SDK_INT < 24 || n.areNotificationsEnabled()), "partout" to n.isNotificationPolicyAccessGranted)
    }

    /** Montre ce qui vient de commencer, retire ce qui est fait ou déplacé, et pose l'alarme suivante. [appli] : le plan
     *  vient de changer dans l'appli ; une heure choisie dans le passé ne sonne pas. */
    fun actualiser(c: Context, appli: Boolean = false) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val n = notifs(c)
        canal(n)
        val plan = plan(c)
        val maintenant = System.currentTimeMillis()
        var vu = memoire(c).getLong("vu", maintenant)
        if (appli) vu = maxOf(vu, maintenant - 60_000)
        val cles = plan.map { it.cle }.toSet()
        for (x in n.activeNotifications) if (x.tag != null && x.tag != "essai" && x.tag !in cles) n.cancel(x.tag, x.id)
        val aMontrer = plan.filter { it.debut in (vu + 1)..maintenant && (it.fin == 0L || it.fin > maintenant) }
        for (x in aMontrer) montrer(c, n, x, maintenant)
        if (aMontrer.isNotEmpty() && n.areNotificationsEnabled()) rallumer(c)
        memoire(c).edit().putLong("vu", maintenant).apply()
        alarme(c, plan.filter { it.debut > maintenant }.minOfOrNull { it.debut })
    }

    private fun canal(n: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        n.deleteNotificationChannel("rappels") // celui d'avant la 2.41
        n.createNotificationChannel(NotificationChannel(CANAL, "À l'heure", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Ce qu'il y a à faire, au moment de le faire."
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            enableVibration(true)
            // Sans l'accès à « Ne pas déranger », Android l'ignore ; une fois donné, il suffit de le redire.
            setBypassDnd(n.isNotificationPolicyAccessGranted)
        })
    }

    private fun montrer(c: Context, n: NotificationManager, x: Alerte, maintenant: Long) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val ouvrir = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val b = Notification.Builder(c, CANAL)
            .setSmallIcon(R.drawable.ic_notif)
            .setColor(0xFFE2B33C.toInt())
            .setContentTitle(x.nom)
            .setContentIntent(ouvrir)
            .setAutoCancel(true)
            .setWhen(x.debut)
            .setShowWhen(true)
            // Comme un réveil : « Ne pas déranger » laisse passer les alarmes, même sans l'accès.
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
        if (x.detail.isNotEmpty()) b.setContentText(x.detail).setStyle(Notification.BigTextStyle().bigText(x.detail))
        if (x.fin > 0) b.setTimeoutAfter(x.fin - maintenant)
        pastille(c, x.sujet)?.let { b.setLargeIcon(it) }
        n.notify(x.cle, ID, b.build())
    }

    /** L'icône de la tâche, la même que dans l'appli et le widget. */
    private fun pastille(c: Context, sujet: String): Bitmap? {
        val d = c.getDrawable(lookDrawable(sujet)) ?: return null
        val t = (48 * c.resources.displayMetrics.density).toInt()
        return Bitmap.createBitmap(t, t, Bitmap.Config.ARGB_8888).also {
            d.setBounds(0, 0, t, t)
            d.draw(Canvas(it))
        }
    }

    /** En silencieux, ni son ni vibration : l'écran s'allume quelques secondes, pour la voir. */
    @Suppress("DEPRECATION")
    private fun rallumer(c: Context) {
        val p = c.getSystemService(PowerManager::class.java)
        if (p.isInteractive) return
        try {
            p.newWakeLock(PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP, "bim:heure").acquire(ALLUME)
        } catch (e: SecurityException) {
            // Refusé par le téléphone : la notification est là quand même.
        }
    }

    /** « Essayer », dans les réglages : le vrai chemin, dans dix secondes, le temps de verrouiller le téléphone. */
    fun essayer(c: Context) = alarme(c, System.currentTimeMillis() + 10_000, ESSAI)

    fun essai(c: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val n = notifs(c)
        canal(n)
        val la = System.currentTimeMillis()
        montrer(c, n, Alerte("essai", la, la + 60_000, "Voilà comment Bim te prévient", "", "rappel"), la)
        rallumer(c)
    }

    private fun alarme(c: Context, quand: Long?, action: String? = null) {
        val a = c.getSystemService(AlarmManager::class.java)
        val p = PendingIntent.getBroadcast(
            c, 0, Intent(c, AlertesReceiver::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        if (quand == null) return a.cancel(p)
        // À la minute, même téléphone en veille. Sans le droit d'être exact, Android peut la décaler un peu.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || a.canScheduleExactAlarms()) {
            a.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, quand, p)
        } else {
            a.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, quand, p)
        }
    }

    /** Demande le droit de prévenir, une fois : ensuite, c'est dans les réglages du téléphone. */
    fun demander(activite: MainActivity) {
        if (Build.VERSION.SDK_INT >= 33 &&
            activite.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) activite.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4208)
    }

    /** Ouvre le réglage du téléphone qui manque : les notifications de Bim, sinon l'accès à « Ne pas déranger ». */
    fun autoriser(activite: MainActivity) {
        val paquet = activite.packageName
        val ecrans = if (etat(activite)["notifs"] == false) {
            listOf(Intent("android.settings.APP_NOTIFICATION_SETTINGS").putExtra("android.provider.extra.APP_PACKAGE", paquet))
        } else {
            listOf(
                // La page de Bim directement, quand le téléphone la connaît ; sinon la liste des applis.
                Intent("android.settings.NOTIFICATION_POLICY_ACCESS_DETAIL_SETTINGS")
                    .setData(android.net.Uri.parse("package:$paquet")),
                Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
            )
        }
        for (e in ecrans) try {
            return activite.startActivity(e)
        } catch (x: Exception) {
            continue
        }
    }
}

/** L'heure est venue, le téléphone redémarre, l'appli est mise à jour ou l'horloge change : on regarde où on en est. */
class AlertesReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Alertes.ESSAI) return Alertes.essai(context)
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) MiseAJour.posee(context)
        Alertes.actualiser(context)
        Rafraichir.programmer(context)
    }
}
