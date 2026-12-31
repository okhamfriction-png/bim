package com.okhamfriction.bim

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Widget d'écran d'accueil : à gauche (4/6), la journée heure par heure puis le To do ; à droite (2/6), la
 * date et où en est le travail effectif de la journée ; la santé d'hier en bas. Il montre la même chose que
 * l'ordre du jour de l'appli, en plus court : les points en pastille verte, l'heure et le nom de ce qui reste
 * à faire. Il ne montre que les lignes qui tiennent entières dans sa hauteur, et compte les autres. Chaque
 * moitié a son « + », comme dans l'appli.
 * Il lit le résumé que l'appli écrit dans ses préférences sous la clé « widget ».
 */
class BimWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) show(context, manager, id)
    }

    /** Agrandi ou rétréci : le nombre de lignes suit. */
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        show(context, manager, id)
    }

    companion object {
        /** Ce que demande un « + » du widget à l'appli : « tache » ou « rappel » (lu par MainActivity). */
        const val PLUS = "com.okhamfriction.bim.PLUS"

        private fun show(context: Context, manager: AppWidgetManager, id: Int) {
            val o = manager.getAppWidgetOptions(id)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Un pliable a plusieurs tailles, plié et déplié : une mise en page pour chacune.
                @Suppress("DEPRECATION")
                val sizes = o.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
                    ?.distinct()?.take(16)
                if (!sizes.isNullOrEmpty()) {
                    return manager.updateAppWidget(id, RemoteViews(sizes.associateWith { build(context, it.height) }))
                }
            }
            val portrait = context.resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT
            val h = o.getInt(
                if (portrait) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT
            )
            manager.updateAppWidget(id, build(context, h.toFloat()))
        }

        /**
         * Combien de lignes tiennent entières dans [free] dp, et à quelle taille de texte. [cut] : la
         * première ligne sous le trait (0 : pas de trait). Le texte se resserre un peu avant qu'on
         * renonce à une ligne ; s'il en manque, la place de « + 2 » est gardée.
         */
        fun fit(free: Float, count: Int, cut: Int, scale: Float): Pair<Int, Float> {
            fun cost(n: Int, sp: Float): Float =
                n * (maxOf(sp * LINE * scale, ICON) + 8f) + (if (cut in 1 until n) 9f else 0f) +
                    (if (n < count) 15f * LINE * scale else 0f)
            for (sp in floatArrayOf(23f, 21f)) if (cost(count, sp) <= free) return count to sp
            var n = count - 1
            while (n > 1 && cost(n, 21f) > free) n--
            return maxOf(n, 1) to 21f
        }
        /** La hauteur d'une ligne de texte, pour une taille de 1 ; une icône fait 28 dp. */
        private const val LINE = 1.36f
        private const val ICON = 28f
        /** La ligne de santé, avec son trait. */
        private const val HEALTH = 41f

        private val taskIds = intArrayOf(
            R.id.t1, R.id.t2, R.id.t3, R.id.t4, R.id.t5, R.id.t6, R.id.t7, R.id.t8, R.id.t9
        )
        /** Le trait au-dessus de chaque ligne, sauf la première. */
        private val lineIds = intArrayOf(
            0, R.id.s2, R.id.s3, R.id.s4, R.id.s5, R.id.s6, R.id.s7, R.id.s8, R.id.s9
        )
        /** Une journée pleine : huit heures de travail effectif, comme dans l'appli. */
        private const val PLEINE = 480
        /** « 7 h 30 », « 45 min ». */
        private fun dur(m: Int): String =
            if (m in 1..59) "$m min" else "${m / 60}\u00A0h${if (m % 60 == 0) "" else "\u00A0%02d".format(m % 60)}"
        /** Une case santé : sa clé, sa place, son sujet, sa couleur, et son émoji dans une médaille. */
        private class Health(val key: String, val view: Int, val look: String, val color: Int, val emoji: String)
        private val healths = listOf(
            Health("p", R.id.h1, "physique", 0xFF22C55E.toInt(), "💚"),
            Health("m", R.id.h2, "mentale", 0xFF8B5CF6.toInt(), "🧠"),
            Health("r", R.id.h3, "reveil", 0xFFF59E0B.toInt(), "⏰"),
            Health("l", R.id.h4, "lecture", 0xFF0EA5E9.toInt(), "📖"),
            Health("t", R.id.h5, "telephone", 0xFF14B8A6.toInt(), "📵")
        )
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, BimWidget::class.java))
            for (id in ids) show(context, manager, id)
        }

        /** L'appli, ouverte par un « + » du widget, sur la bonne saisie. */
        private fun plus(context: Context, code: Int, what: String): PendingIntent = PendingIntent.getActivity(
            context, code, Intent(context, MainActivity::class.java).setAction(PLUS).putExtra(PLUS, what),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        /** [height] : la hauteur du widget en dp ; 0 si le lanceur ne la dit pas. */
        private fun build(context: Context, height: Float): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.bim_widget)
            val open = PendingIntent.getActivity(
                context, 0, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.root, open)
            views.setOnClickPendingIntent(R.id.plus_tache, plus(context, 1, "tache"))
            views.setOnClickPendingIntent(R.id.plus_rappel, plus(context, 2, "rappel"))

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
                        val goal = healths.firstOrNull { it.key == m.optString("k") }?.emoji.orEmpty()
                        "${m.optString("r")}$goal\u00A0${m.optInt("j")}\u00A0j"
                    }
            }.orEmpty()
            views.setTextViewText(R.id.series, medals.joinToString("   "))
            views.setViewVisibility(R.id.series, View.VISIBLE) // même vide, elle pousse le « + » à droite

            // Gauche : la journée, chaque ligne à son heure, puis le To do, dont on ne voit que les priorités
            // choisies (P0 d'office). Ce qui est fait n'y est plus, ni une ligne d'agenda passée.
            val prios = WidgetPrefs.prios(context)
            val day = data?.optJSONObject("days")?.optJSONObject(today)
            val clock = Calendar.getInstance()
            val nowMin = clock.get(Calendar.HOUR_OF_DAY) * 60 + clock.get(Calendar.MINUTE)
            val tasks = ArrayList<JSONObject>()
            day?.optJSONArray("lines")?.let { l ->
                for (i in 0 until l.length()) {
                    val x = l.optJSONObject(i) ?: continue
                    if (x.optInt("end", 24 * 60) >= nowMin) tasks.add(x)
                }
                // D'abord ce qui est en cours et ce qui vient, puis ce qui attend son heure, puis les retards.
                tasks.sortBy { x ->
                    val f = x.optInt("f", 24 * 60)
                    if (f > nowMin) 0 else if (f < 0) 1 else 2
                }
            }
            val cutAt = tasks.size // ici commence le To do
            data?.optJSONArray("tasks")?.let { l ->
                for (i in 0 until l.length()) {
                    val x = l.optJSONObject(i) ?: continue
                    if (x.optInt("p", 2) in prios) tasks.add(x)
                }
            }
            // La santé d'hier, en bas. Sur un widget trop bas pour elle, une tâche passe d'abord.
            val eve = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -1) }.time
            // Ce qui reste aux tâches : sans les marges, l'en-tête, la santé, et un peu d'air.
            val scale = context.resources.configuration.fontScale
            val room = height - 14f - (maxOf(24f * LINE * scale + 6f, 40f) + 4f) - 3f
            val health = data?.optJSONObject("sante")
                ?.optJSONObject(SimpleDateFormat("yyyy-MM-dd", Locale.US).format(eve))
                ?.takeIf { height <= 0f || room - HEALTH >= ICON + 8f }
            val free = if (health == null) room else room - HEALTH
            val (rows, sp) = if (height <= 0f) taskIds.size to 23f else fit(free, tasks.size, cutAt, scale)
            val seen = minOf(rows, taskIds.size)
            for (i in taskIds.indices) {
                val t = if (i < seen) tasks.getOrNull(i) else null
                // Le trait, comme dans l'appli : au-dessus, ce qui est du jour ; en dessous, ce
                // qui reste tant que ce n'est pas fait.
                if (i > 0) {
                    views.setViewVisibility(lineIds[i], if (t != null && i == cutAt) View.VISIBLE else View.GONE)
                }
                if (t == null) {
                    views.setViewVisibility(taskIds[i], View.GONE)
                    continue
                }
                // Son icône dit ce que c'est, la même que dans l'appli ; devant le nom, son heure. Une tâche
                // qui compte porte son compte du jour : « 1/15 » ; une vidéo, l'étape où elle en est.
                val look = if (i < cutAt) t.optString("i", "evenement") else t.optString("ty")
                views.setTextViewCompoundDrawablesRelative(taskIds[i], lookDrawable(look), 0, 0, 0)
                val hour = t.optString("h", "")
                val n = t.optString("n", "")
                val name = if (i < cutAt) t.optString("l") else t.optString("t")
                val line = SpannableString("${if (hour.isEmpty()) "" else "$hour  "}$name${if (n.isEmpty()) "" else "  $n"}")
                if (hour.isNotEmpty()) {
                    // Passée sans être faite, son heure est grise, comme dans l'appli.
                    val tint = if (t.optInt("f", 24 * 60) <= nowMin) 0xFF94A3B8.toInt() else 0xFFF59E0B.toInt()
                    line.setSpan(ForegroundColorSpan(tint), 0, hour.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                    line.setSpan(RelativeSizeSpan(.82f), 0, hour.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
                if (n.isNotEmpty()) {
                    line.setSpan(ForegroundColorSpan(0xFF94A3B8.toInt()), line.length - n.length, line.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
                views.setTextViewText(taskIds[i], line)
                views.setTextViewTextSize(taskIds[i], TypedValue.COMPLEX_UNIT_SP, sp)
                views.setViewVisibility(taskIds[i], View.VISIBLE)
            }
            val more = tasks.size - seen
            views.setTextViewText(R.id.more, "+ $more")
            views.setViewVisibility(R.id.more, if (more > 0) View.VISIBLE else View.GONE)
            if (data == null || tasks.isEmpty()) {
                views.setTextViewCompoundDrawablesRelative(taskIds[0], 0, 0, 0, 0)
                views.setTextViewText(taskIds[0], if (day == null) "Ouvre Bim pour remplir le widget" else "✅  Tout est fait")
                views.setViewVisibility(taskIds[0], View.VISIBLE)
            }

            // Droite : la date, la semaine, puis le travail effectif de la journée.
            views.setTextViewText(
                R.id.right_title,
                SimpleDateFormat("EEE d MMM", Locale.FRENCH).format(Date()).replaceFirstChar { it.uppercase() }
            )
            val week = day?.optString("week", "") ?: ""
            views.setTextViewText(R.id.week, week)
            views.setTextColor(
                R.id.week,
                if (day?.optBoolean("kids", false) == true) 0xFFEC4899.toInt() else 0xFF0EA5E9.toInt()
            )
            views.setViewVisibility(R.id.week, if (week.isEmpty()) View.GONE else View.VISIBLE)
            // Les huit heures y sont, ou pas : une coche ou un avertissement, la barre qui se remplit, ce qui
            // manque et l'heure où le travail finit.
            val work = day?.optInt("work", -1) ?: -1
            if (work < 0) {
                for (v in intArrayOf(R.id.w1, R.id.bar, R.id.w2, R.id.w3)) views.setViewVisibility(v, View.GONE)
            } else {
                val lack = maxOf(0, PLEINE - work)
                val color = if (lack == 0) 0xFF22C55E.toInt() else if (lack <= 120) 0xFFF59E0B.toInt() else 0xFFEF4444.toInt()
                views.setTextViewText(R.id.w1, "${if (lack == 0) "✅" else "⚠️"}\u00A0${dur(work)}")
                views.setTextColor(R.id.w1, color)
                views.setProgressBar(R.id.bar, PLEINE, minOf(work, PLEINE), false)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    views.setColorStateList(R.id.bar, "setProgressTintList", ColorStateList.valueOf(color))
                }
                views.setTextViewText(R.id.w2, "Il manque ${dur(lack)}")
                val fin = day?.optInt("fin", -1) ?: -1
                views.setTextViewText(R.id.w3, "Fin à ${if (fin % 1440 == 0) "minuit" else dur(fin % 1440)}")
                views.setViewVisibility(R.id.w1, View.VISIBLE)
                views.setViewVisibility(R.id.bar, View.VISIBLE)
                views.setViewVisibility(R.id.w2, if (lack > 0) View.VISIBLE else View.GONE)
                views.setViewVisibility(R.id.w3, if (fin >= 0) View.VISIBLE else View.GONE)
            }

            // En bas : la santé d'hier, case par case. Deux coches pour deux paniers, une pour un,
            // une croix rouge pour ce qui n'a pas été tenu.
            if (health == null) {
                views.setViewVisibility(R.id.sante, View.GONE)
                views.setViewVisibility(R.id.sante_line, View.GONE)
            } else {
                for (h in healths) {
                    val level = health.optInt(h.key, 0)
                    views.setTextViewCompoundDrawablesRelative(h.view, lookDrawable(h.look), 0, 0, 0)
                    views.setTextViewText(h.view, if (level >= 2) "✓✓" else if (level == 1) "✓" else "✗")
                    views.setTextColor(h.view, if (level > 0) h.color else 0xFFEF4444.toInt())
                }
                views.setViewVisibility(R.id.sante, View.VISIBLE)
                views.setViewVisibility(R.id.sante_line, View.VISIBLE)
            }
            return views
        }
    }
}
