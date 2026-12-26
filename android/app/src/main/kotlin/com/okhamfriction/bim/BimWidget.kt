package com.okhamfriction.bim

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.text.SpannableString
import android.text.SpannableStringBuilder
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
 * Widget d'écran d'accueil : le To do à gauche (4/6), l'agenda du jour à droite (2/6), la santé
 * d'hier en bas. Il montre la même chose que l'ordre du jour de l'appli : les points en pastille
 * verte, ce qui reste à faire.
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
        /** Le trait au-dessus de chaque ligne, sauf la première. */
        private val lineIds = intArrayOf(
            0, R.id.s2, R.id.s3, R.id.s4, R.id.s5, R.id.s6, R.id.s7, R.id.s8, R.id.s9
        )
        /** Les types de l'écran Tout : icône et couleur, les mêmes que dans l'appli. */
        private fun typeLook(ty: String): Pair<String, Int> = when (ty) {
            "appel" -> Pair("📞", 0xFFEF4444.toInt())
            "video" -> Pair("🎬", 0xFF8B5CF6.toInt())
            "youtube" -> Pair("▶️", 0xFFF03A2E.toInt()) // les vidéos de Publier, par format
            "short" -> Pair("📱", 0xFF8B5CF6.toInt())
            "micro" -> Pair("🎤", 0xFF0EA5E9.toInt())
            "maxime" -> Pair("🪧", 0xFFF59E0B.toInt())
            "theatre" -> Pair("🎭", 0xFFD946EF.toInt())
            "drague" -> Pair("💘", 0xFFEC4899.toInt())
            "menage" -> Pair("🧹", 0xFF84CC16.toInt())
            "rappel" -> Pair("🔔", 0xFF10B981.toInt())
            else -> Pair("📄", 0xFF94A3B8.toInt())
        }
        private val typeNames = mapOf(
            "appel" to "Appel", "video" to "Vidéo", "youtube" to "YouTube", "short" to "Short", "micro" to "Micro",
            "maxime" to "Maxime", "theatre" to "Théâtre", "drague" to "Drague", "menage" to "Ménage",
            "rappel" to "Rappel", "admin" to "Admin"
        )
        private val agendaIds = intArrayOf(R.id.a1, R.id.a2, R.id.a3)
        /** Les cinq cases santé, dans l'ordre de l'appli : clé, icône, couleur de la colonne. */
        private val healthLook = listOf(
            Triple("p", "💚", 0xFF22C55E.toInt()),
            Triple("m", "🧠", 0xFF8B5CF6.toInt()),
            Triple("r", "⏰", 0xFFF59E0B.toInt()),
            Triple("l", "📖", 0xFF0EA5E9.toInt()),
            Triple("t", "📱", 0xFF14B8A6.toInt())
        )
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

            // En tête : les points de la semaine, comme dans l'appli. Le nombre, puis le ballon :
            // pas de mot, le ballon dit ce qu'on compte.
            if (data == null) {
                views.setViewVisibility(R.id.score, View.GONE)
            } else {
                views.setTextViewText(R.id.score, "${data.optInt("pts", 0)} 🏀")
                views.setViewVisibility(R.id.score, View.VISIBLE)
            }

            // À côté : les médailles des séries, « 🥈🧠 17 j ». Une série n'y reste que le temps où elle
            // tient à coup sûr : au-delà, il faut rouvrir l'appli pour savoir.
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
            val medals = data?.optJSONArray("series")?.let { l ->
                (0 until l.length()).mapNotNull { l.optJSONObject(it) }
                    .filter { it.optString("f") >= today }
                    .map { m ->
                        val goal = healthLook.firstOrNull { it.first == m.optString("k") }?.second
                            ?: typeLook(m.optString("ty")).first
                        "${m.optString("r")}$goal\u00A0${m.optInt("j")}\u00A0j"
                    }
            }.orEmpty()
            views.setTextViewText(R.id.series, medals.joinToString("   "))
            views.setViewVisibility(R.id.series, if (medals.isEmpty()) View.GONE else View.VISIBLE)

            // Gauche : Today en entier, puis le To do, dont on ne voit que les priorités choisies
            // (P0 d'office, comme dans l'appli). Ce qui est fait n'y est plus.
            val prios = WidgetPrefs.prios(context)
            val every = data?.optJSONArray("tasks")
            val tasks = ArrayList<JSONObject>()
            if (every != null) {
                for (i in 0 until every.length()) {
                    val t = every.optJSONObject(i) ?: continue
                    if (!t.optBoolean("stay") || t.optInt("p", 2) in prios) tasks.add(t)
                }
            }
            for (i in taskIds.indices) {
                val t = tasks.getOrNull(i)
                // Le trait, comme dans l'appli : au-dessus, ce qui est du jour ; en dessous, ce
                // qui reste tant que ce n'est pas fait.
                if (i > 0) {
                    val cut = t != null && t.optBoolean("stay") && !tasks[i - 1].optBoolean("stay")
                    views.setViewVisibility(lineIds[i], if (cut) View.VISIBLE else View.GONE)
                }
                if (t == null) {
                    views.setViewVisibility(taskIds[i], View.GONE)
                    continue
                }
                // Le type dit tout : son icône, son nom court dans sa couleur, puis le titre.
                val ty = t.optString("ty", "admin")
                val (icon, color) = typeLook(ty)
                val name = typeNames[ty] ?: "Admin"
                // Une tâche qui compte porte son compte du jour, comme sur sa ligne : « 1/15 » ;
                // une vidéo, l'étape où elle en est.
                val n = t.optString("n", "")
                val line = SpannableString("$icon  $name  ${t.optString("t")}${if (n.isEmpty()) "" else "  $n"}")
                val at = icon.length + 2
                line.setSpan(ForegroundColorSpan(color), at, at + name.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                if (n.isNotEmpty()) {
                    line.setSpan(ForegroundColorSpan(0xFF94A3B8.toInt()), line.length - n.length, line.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
                views.setTextViewText(taskIds[i], line)
                views.setViewVisibility(taskIds[i], View.VISIBLE)
            }
            if (data == null || tasks.isEmpty()) {
                views.setTextViewText(taskIds[0], when {
                    data == null -> "Ouvre Bim pour remplir le widget"
                    // Il reste des tâches, mais dans des priorités qu'on ne montre pas.
                    (every?.length() ?: 0) > 0 -> "✅  Rien en ${prios.joinToString(", ") { "P$it" }}"
                    else -> "✅  Tout est fait"
                })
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

            // En bas : la santé d'hier, case par case. Deux coches pour deux paniers, une pour un,
            // une croix rouge pour ce qui n'a pas été tenu.
            val eve = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -1) }.time
            val health = data?.optJSONObject("sante")
                ?.optJSONObject(SimpleDateFormat("yyyy-MM-dd", Locale.US).format(eve))
            if (health == null) {
                views.setViewVisibility(R.id.sante, View.GONE)
                views.setViewVisibility(R.id.sante_line, View.GONE)
            } else {
                val line = SpannableStringBuilder("Hier")
                for ((k, icon, color) in healthLook) {
                    val level = health.optInt(k, 0)
                    line.append("   ").append(icon).append(" ")
                    val at = line.length
                    line.append(if (level >= 2) "✓✓" else if (level == 1) "✓" else "✗")
                    line.setSpan(
                        ForegroundColorSpan(if (level > 0) color else 0xFFEF4444.toInt()),
                        at, line.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                    )
                }
                views.setTextViewText(R.id.sante, line)
                views.setViewVisibility(R.id.sante, View.VISIBLE)
                views.setViewVisibility(R.id.sante_line, View.VISIBLE)
            }
            return views
        }
    }
}
