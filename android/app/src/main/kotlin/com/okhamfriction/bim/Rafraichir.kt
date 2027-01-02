package com.okhamfriction.bim

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint
import io.flutter.plugin.common.MethodChannel

/**
 * Appli fermée, relit les données tous les quarts d'heure : une tâche cochée, déplacée ou échangée sur le Mac ne doit
 * pas sonner comme si de rien n'était. L'appli tourne sans écran (`rafraichir`, lib/main.dart), n'écrit rien dans les
 * données, met à jour le widget et les alertes, et dit s'il y a une nouvelle version de Bim (MiseAJour.kt).
 */
class Rafraichir : JobService() {
    private var moteur: FlutterEngine? = null
    private val fil = Handler(Looper.getMainLooper())

    override fun onStartJob(params: JobParameters): Boolean {
        if (MainActivity.visible) return false // ouverte, elle se synchronise toute seule
        return try {
            val l = FlutterInjector.instance().flutterLoader()
            l.startInitialization(applicationContext)
            l.ensureInitializationComplete(applicationContext, null)
            val m = FlutterEngine(applicationContext)
            moteur = m
            MethodChannel(m.dartExecutor.binaryMessenger, "bim/widget").setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> {
                        BimWidget.refresh(applicationContext)
                        Alertes.actualiser(applicationContext)
                        result.success(null)
                    }
                    "fini" -> {
                        result.success(null)
                        fil.post { finir(params) }
                    }
                    else -> result.notImplemented()
                }
            }
            MiseAJour.brancher(m.dartExecutor.binaryMessenger, applicationContext, null)
            m.dartExecutor.executeDartEntrypoint(DartEntrypoint(l.findAppBundlePath(), "rafraichir"))
            fil.postDelayed({ finir(params) }, 60_000)
            true
        } catch (e: Exception) {
            finir(null)
            false
        }
    }

    override fun onStopJob(params: JobParameters): Boolean {
        finir(null)
        return false
    }

    private fun finir(params: JobParameters?) {
        fil.removeCallbacksAndMessages(null)
        moteur?.destroy()
        moteur = null
        if (params != null) jobFinished(params, false)
    }

    companion object {
        private const val ID = 41

        /** Posé une fois ; le reposer remettrait le quart d'heure à zéro. */
        fun programmer(c: Context) {
            val s = c.getSystemService(JobScheduler::class.java)
            if (s.allPendingJobs.any { it.id == ID }) return
            s.schedule(
                JobInfo.Builder(ID, ComponentName(c, Rafraichir::class.java))
                    .setPeriodic(15 * 60_000L)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .build()
            )
        }
    }
}
