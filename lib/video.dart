// Les vidéos de Publier. Ses étapes, son titre et son texte se règlent là-bas (`bim video`) : ici
// on lit où elle en est, et c'est tout. Fermée : son format, son titre, l'étape en cours. Dépliée :
// une ligne sur l'idée, et les étapes. Seuls sa priorité et son jour se choisissent dans Bim.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'corbeille.dart';
import 'models.dart';
import 'prevoir.dart';
import 'store.dart';
import 'tout.dart';
import 'types.dart';
import 'ui.dart';
import 'tournage.dart';

const _fait = Color(0xFF22C55E);

/// Une étape touchée du doigt : on dit où elle se valide, plutôt que de ne rien faire.
void _ailleurs(BuildContext context) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(const SnackBar(
      duration: Duration(seconds: 2), content: Text('Ça se valide dans Publier.')));

/// Régler une tâche : sa fiche ; pour une vidéo de Publier, le peu qui se choisit ici.
Future<void> openTask(BuildContext context, Task t) =>
    sheet<void>(context, t.fromPublier ? VideoSheet(t) : TaskSheet(task: t));

class VideoLine extends StatefulWidget {
  final Task task;
  final bool showPrio;
  final Widget? avant; // son heure, dans la journée
  final int duree; // le temps qu'elle y prend, en minutes
  final Widget? apres; // son calendrier, au bout de la ligne
  const VideoLine(this.task, {this.showPrio = false, this.avant, this.duree = 0, this.apres, super.key});
  @override
  State<VideoLine> createState() => _VideoLineState();
}

class _VideoLineState extends State<VideoLine> {
  bool open = false, script = false;

  /// Ce qu'on fait du script : le lire ici, le lire en grand, le copier.
  Widget _geste(IconData icon, double size, String label, VoidCallback act) {
    final p = Pal.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: act,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(children: [
          SizedBox(width: 21, height: 21, child: Icon(icon, size: size, color: p.sub)),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.sub)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = widget.task;
    final c = taskLook(t).$2;
    final next = t.nextSub;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        onTap: () => setState(() => open = !open),
        child: Padding(
          padding: widget.avant == null ? const EdgeInsets.fromLTRB(8, 5, 12, 5) : margeJour,
          child: Row(children: [
            ?widget.avant,
            // À la place de la case : le chemin parcouru. Il avance tout seul.
            IconButton(
              onPressed: () => _ailleurs(context),
              tooltip: '${t.subsDone} étape${t.subsDone > 1 ? 's' : ''} sur ${t.subs.length}',
              icon: SizedBox(
                width: 21,
                height: 21,
                child: CircularProgressIndicator(
                    value: t.subs.isEmpty ? 0 : t.subsDone / t.subs.length,
                    strokeWidth: 3.2,
                    strokeCap: StrokeCap.round,
                    color: c,
                    backgroundColor: c.withValues(alpha: .22)),
              ),
              visualDensity: VisualDensity.compact,
            ),
            TypeDot.of(t, size: 30),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                NomEtDuree(
                    Text(t.title,
                        maxLines: open ? 3 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14, height: 1.25, fontWeight: FontWeight.w600, color: p.ink)),
                    widget.duree),
                if (!open && next != null)
                  Text(next.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, height: 1.3, color: p.sub)),
              ]),
            ),
            JourPose(t),
            if (open)
              TaskBin(t)
            else if (widget.showPrio)
              Padding(padding: const EdgeInsets.only(left: 8), child: PrioChip(t.prio)),
            ?widget.apres,
          ]),
        ),
      ),
      if (open)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (t.sousTexte.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 6, 6),
                child: Text(t.sousTexte,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, height: 1.35, color: p.sub)),
              ),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(children: [
                  for (final s in t.subs)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _ailleurs(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                        child: Row(children: [
                          Icon(
                              s.done
                                  ? Icons.check_circle_rounded
                                  : (identical(s, next)
                                      ? Icons.adjust_rounded
                                      : Icons.radio_button_unchecked_rounded),
                              size: 21,
                              color: s.done ? _fait : (identical(s, next) ? c : p.line)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(s.title,
                                style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight:
                                        identical(s, next) ? FontWeight.w800 : FontWeight.w500,
                                    color: identical(s, next) ? p.ink : p.sub)),
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
              IconButton(
                  onPressed: () => sheet(context, VideoSheet(t)),
                  tooltip: 'Priorité, jour',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.more_horiz_rounded, size: 22, color: p.sub)),
            ]),
            // Un short se dit face caméra : son texte est là, replié. Une YouTube n'en a pas.
            if (t.note.trim().isNotEmpty) ...[
              Row(children: [
                Expanded(
                  child: _geste(script ? Icons.expand_less_rounded : Icons.expand_more_rounded, 21,
                      script ? 'Replier' : 'Script', () => setState(() => script = !script)),
                ),
                RoundAct(Icons.copy_rounded, 'Copier', c, () async {
                  final said = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: t.note));
                  said.showSnackBar(const SnackBar(content: Text('Script copié')));
                }),
              ]),
              _geste(Icons.open_in_full_rounded, 17, 'Mode tournage',
                  () => ouvrirCamera(context, t.title, t.note)),
              if (script) TrameCamera(t.note),
            ],
          ]),
        ),
    ]);
  }
}

/// Ce qui se choisit ici pour une vidéo : sa priorité, son jour, et la retirer.
class VideoSheet extends StatelessWidget {
  final Task task;
  const VideoSheet(this.task, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = Pal.of(context);
        final t = task;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            TypeDot.of(t, size: 30),
            const SizedBox(width: 11),
            Expanded(
              child: Text(t.title,
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: p.ink)),
            ),
          ]),
          const SizedBox(height: 16),
          PrioPicks(t.prio, (i) {
            HapticFeedback.selectionClick();
            store.setPrio(t, i);
          }),
          const SizedBox(height: 10),
          Row(children: [
            Gestes(t),
            const Spacer(),
            IconButton(
                tooltip: 'Retirer de Bim',
                onPressed: () {
                  final says = ScaffoldMessenger.of(context);
                  store.remove(t);
                  Navigator.pop(context);
                  sayUndo(says, 'Retirée : ${t.title}', () => store.putBack(t));
                },
                icon: Icon(Icons.delete_outline_rounded, color: p.sub)),
          ]),
        ]);
      });
}
