package com.okhamfriction.bim

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Widget d'écran d'accueil : les tâches du sprint à gauche (4/6), l'agenda du jour à droite (2/6).
 * Il lit le résumé que l'appli écrit dans ses préférences sous la clé « widget ».
 */
class BimWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context))
    }

    companion object {
        private val taskIds = intArrayOf(
            R.id.t1, R.id.t2, R.id.t3, R.id.t4, R.id.t5, R.id.t6, R.id.t7, R.id.t8, R.id.t9
        )
        private val prioColors = intArrayOf(
            0xFFEF4444.toInt(), 0xFFF97316.toInt(), 0xFF3B82F6.toInt(), 0xFF64748B.toInt(), 0xFF94A3B8.toInt()
        )
        private val agendaIds = intArrayOf(R.id.a1, R.id.a2, R.id.a3)
        /** Fond et icône d'une tâche d'après sa catégorie. */
        private fun look(cat: String, call: Boolean): Pair<Int, String> = when {
            call -> Pair(R.drawable.bim_w_mission, "📞")
            cat == "Mission" -> Pair(R.drawable.bim_w_mission, "💼")
            cat == "Contenu" -> Pair(R.drawable.bim_w_contenu, "🎬")
            cat == "Destiny" -> Pair(R.drawable.bim_w_destiny, "🎭")
            cat == "Parking" -> Pair(R.drawable.bim_w_parking, "🅿️")
            else -> Pair(R.drawable.bim_w_personnel, "📘")
        }

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, BimWidget::class.java))
            for (id in ids) manager.updateAppWidget(id, build(context))
        }

        private fun build(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.bim_widget)
            val open = PendingIntent.getActivity(
                context, 0, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.root, open)

            val raw = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.widget", null)
            val data = try { if (raw == null) null else JSONObject(raw) } catch (e: Exception) { null }

            // Opacité du fond, réglée dans l'appli (100 = opaque).
            val alpha = WidgetPrefs.alpha(context)
            views.setInt(R.id.bg, "setImageAlpha", alpha * 255 / 100)

            // En tête : les points du sprint et le rythme (avance en vert, retard en rouge).
            if (data == null) {
                views.setViewVisibility(R.id.score, View.GONE)
            } else {
                val pts = data.optInt("pts", 0)
                val total = data.optInt("total", 0)
                val ahead = data.optInt("ahead", 0)
                val tail = when {
                    data.optBoolean("late", false) -> "  sprint à clôturer"
                    ahead > 0 -> "  +$ahead d'avance"
                    ahead < 0 -> "  ${-ahead} de retard"
                    else -> "  dans le rythme"
                }
                val line = SpannableString("$pts / $total pts$tail")
                val at = line.length - tail.length
                val tone = when {
                    data.optBoolean("late", false) -> 0xFFF59E0B.toInt()
                    ahead < 0 -> 0xFFEF4444.toInt()
                    else -> 0xFF16A34A.toInt()
                }
                line.setSpan(ForegroundColorSpan(tone), at, line.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                line.setSpan(StyleSpan(Typeface.BOLD), 0, line.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                views.setTextViewText(R.id.score, line)
                views.setViewVisibility(R.id.score, View.VISIBLE)
            }

            // Gauche : les tâches du sprint, par priorité.
            val prios = WidgetPrefs.prios(context)
            val every = data?.optJSONArray("tasks")
            val tasks = ArrayList<JSONObject>()
            if (every != null) {
                for (i in 0 until every.length()) {
                    val t = every.optJSONObject(i) ?: continue
                    if (t.optInt("p", 2) in prios) tasks.add(t)
                }
            }
            for (i in taskIds.indices) {
                val t = tasks.getOrNull(i)
                if (t == null) {
                    views.setViewVisibility(taskIds[i], View.GONE)
                    continue
                }
                val (_, catIcon) = look(t.optString("c", "Personnel"), t.optBoolean("call", false))
                // Le type de tâche donne l'icône ; sinon celle de la catégorie.
                val icon = if (t.optBoolean("call", false)) catIcon else when (t.optString("k", "")) {
                    "rue" -> "🚶"
                    "paris" -> "🎥"
                    "montee" -> "🎬"
                    "short" -> "📱"
                    "rangement" -> "🗂️"
                    "echauffement" -> "🔥"
                    else -> catIcon
                }
                // Icône, priorité en couleur, titre : pas de fond.
                val prio = t.optInt("p", 2).coerceIn(0, 4)
                val line = SpannableString("$icon  P$prio  ${t.optString("t")}")
                val at = icon.length + 2
                line.setSpan(ForegroundColorSpan(prioColors[prio]), at, at + 2, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                views.setTextViewText(taskIds[i], line)
                views.setViewVisibility(taskIds[i], View.VISIBLE)
            }
            if (data == null || tasks.isEmpty()) {
                views.setTextViewText(taskIds[0], if (data == null) "Ouvre Bim pour remplir le widget" else "✅  Rien en cours")
                views.setViewVisibility(taskIds[0], View.VISIBLE)
            }

            // Droite : l'agenda du jour.
            val now = Date()
            val key = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
            views.setTextViewText(
                R.id.right_title,
                SimpleDateFormat("EEE d MMM", Locale.FRENCH).format(now).replaceFirstChar { it.uppercase() }
            )
            val day = data?.optJSONObject("days")?.optJSONObject(key)
            val week = day?.optString("week", "") ?: ""
            views.setTextViewText(R.id.week, week)
            views.setTextColor(
                R.id.week,
                if (day?.optBoolean("kids", false) == true) 0xFFEC4899.toInt() else 0xFF0EA5E9.toInt()
            )
            views.setViewVisibility(R.id.week, if (week.isEmpty()) View.GONE else View.VISIBLE)
            // Seulement ce qui reste de la journée.
            val cal = Calendar.getInstance()
            val nowMin = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
            val all = day?.optJSONArray("lines")
            val left = ArrayList<JSONObject>()
            if (all != null) {
                for (i in 0 until all.length()) {
                    val l = all.optJSONObject(i) ?: continue
                    if (l.optInt("end", 24 * 60) >= nowMin) left.add(l)
                }
            }
            for (i in agendaIds.indices) {
                val l = left.getOrNull(i)
                if (l == null) {
                    views.setViewVisibility(agendaIds[i], View.GONE)
                    continue
                }
                val hour = l.optString("h")
                val text = SpannableString("$hour  ${l.optString("l")}")
                text.setSpan(StyleSpan(Typeface.BOLD), 0, hour.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                text.setSpan(ForegroundColorSpan(0xFFF59E0B.toInt()), 0, hour.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                views.setTextViewText(agendaIds[i], text)
                views.setViewVisibility(agendaIds[i], View.VISIBLE)
            }
            if (left.isEmpty()) {
                views.setTextViewText(
                    agendaIds[0],
                    if (day == null) "Ouvre Bim" else if (all == null || all.length() == 0) "Rien de fixe" else "Plus rien de fixe"
                )
                views.setViewVisibility(agendaIds[0], View.VISIBLE)
            }
            return views
        }
    }
}
