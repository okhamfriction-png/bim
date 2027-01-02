package com.okhamfriction.bim

import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Bundle
import android.provider.ContactsContract.CommonDataKinds.Phone
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var picking: MethodChannel.Result? = null
    private var plus: String? = null // « tache » ou « rappel », demandé par le widget

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Rouverte depuis les applis récentes, Android redonne l'ancienne demande : elle est déjà servie.
        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !old) asked(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        asked(intent)
    }

    override fun onStart() {
        super.onStart()
        visible = true
        MiseAJour.vue(this)
    }

    override fun onStop() {
        visible = false
        super.onStop()
    }

    private fun asked(intent: Intent) {
        if (intent.action == BimWidget.PLUS) plus = intent.getStringExtra(BimWidget.PLUS)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // L'appli prévient le widget d'écran d'accueil quand ses données changent.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bim/widget")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> {
                        BimWidget.refresh(applicationContext)
                        Alertes.actualiser(applicationContext, true)
                        result.success(null)
                    }
                    // Le « + » du widget qui vient d'ouvrir l'appli : dit une fois, puis oublié.
                    "plus" -> {
                        result.success(plus)
                        plus = null
                    }
                    // Réglages du widget : null tant que rien n'a été enregistré côté Android.
                    "config" -> result.success(
                        if (!WidgetPrefs.isSet(applicationContext)) null else mapOf(
                            "alpha" to WidgetPrefs.alpha(applicationContext),
                            "prios" to WidgetPrefs.prios(applicationContext)
                        )
                    )
                    "setConfig" -> {
                        WidgetPrefs.save(
                            applicationContext,
                            call.argument<Int>("alpha") ?: 100,
                            call.argument<List<Int>>("prios") ?: listOf(0)
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // Les alertes à l'heure : ce que le téléphone permet, et de quoi l'autoriser.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bim/alertes")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "etat" -> {
                        Alertes.actualiser(applicationContext, true) // un accès vient peut-être d'être donné
                        Rafraichir.programmer(applicationContext)
                        result.success(Alertes.etat(applicationContext))
                    }
                    "demander" -> {
                        Alertes.demander(this)
                        result.success(null)
                    }
                    "autoriser" -> {
                        Alertes.autoriser(this)
                        result.success(null)
                    }
                    "essayer" -> {
                        Alertes.essayer(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // Une nouvelle version : la repérer, la poser.
        MiseAJour.brancher(flutterEngine.dartExecutor.binaryMessenger, applicationContext, this)
        // Un numéro pris dans les contacts : le carnet d'Android s'ouvre, et seul le contact
        // choisi revient (pas besoin de la permission de lire tout le carnet).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bim/contacts")
            .setMethodCallHandler { call, result ->
                if (call.method != "pick") return@setMethodCallHandler result.notImplemented()
                picking?.success(null)
                picking = result
                try {
                    startActivityForResult(Intent(Intent.ACTION_PICK, Phone.CONTENT_URI), PICK)
                } catch (e: ActivityNotFoundException) {
                    picking = null
                    result.success(null)
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MiseAJour.debrancher()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK) return
        val result = picking ?: return
        picking = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) return result.success(null)
        try {
            contentResolver.query(uri, arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    return result.success(mapOf("name" to (c.getString(0) ?: ""), "tel" to (c.getString(1) ?: "")))
                }
            }
        } catch (e: Exception) {
            // Rien de lisible : comme s'il avait renoncé.
        }
        result.success(null)
    }

    companion object {
        private const val PICK = 4207

        /** À l'écran en ce moment ? La relecture en arrière-plan (Rafraichir) ne sert alors à rien. */
        var visible = false
            private set
    }
}
