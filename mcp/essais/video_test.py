"""Les vidéos de Publier : python3 -B mcp/essais/video_test.py

Tout se passe sur un faux dépôt en mémoire : jamais sur les vraies tâches. `video.json` est relu par les essais du
téléphone (test/video_test.dart) et du bureau (bureau/video.test.mjs) : les trois lisent les mêmes données.
"""
import base64
import contextlib
import copy
import importlib.machinery
import importlib.util
import io
import json
import pathlib
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
ICI = pathlib.Path(__file__).resolve().parent
_l = importlib.machinery.SourceFileLoader("bimcli", str(ICI.parent.parent / "bin" / "bim"))
bim = importlib.util.module_from_spec(importlib.util.spec_from_loader("bimcli", _l))
_l.exec_module(bim)

NOMS = {"youtube": [("ecriture", "Écriture"), ("a_tourner", "Tournage"), ("plans", "Plans Higgsfield"),
                    ("montage", "Montage")], "short": [("ecriture", "Écriture"), ("a_tourner", "Tournage")]}
IDEE = "Pilote — Pourquoi je suis allé voir son nombre d'abonnés.\nCommencer par les 400 abonnés."


def etat(faites=0, ident="S-0002", format="youtube", **plus):
    """L'état que Publier enverrait, avec les `faites` premières étapes validées, une par jour depuis le 21/12."""
    noms = NOMS[format]
    return {"id": ident, "format": format, "titre": "Pourquoi je compare mes abonnés",
            "etat": noms[faites][0] if faites < len(noms) else "traite",
            "etapes": [{"cle": c, "nom": n, "faite": i < faites, "le": f"2026-12-{21 + i}T12:00:00Z" if i < faites else None}
                       for i, (c, n) in enumerate(noms)], **plus}


class Depot(unittest.TestCase):
    """Un dépôt GitHub en mémoire, derrière la vraie commande."""

    def setUp(self):
        self.doc = {"version": 1, "schedule": {}, "tasks": [
            {"id": "yt", "title": "YouTube long", "domain": "Contenu", "priority": 1, "status": "todo", "updatedAt": 5,
             "meta": {"formatIdees": "youtube", "idees": [{"texte": IDEE, "etat": "prevue", "resume": "Mes abonnés"},
                                                          {"texte": "Autre idée", "etat": "reserve"}]}}]}
        self.ecrits, self.panne, self.heure = 0, None, 1_800_000_000_000
        bim.gh, bim.repo = self.gh, lambda: "essai/bim-data"
        bim.now_ms = self.horloge

    def horloge(self):
        self.heure += 1000
        return self.heure

    def gh(self, *args, body=None):
        if self.panne:
            return 1, "", self.panne
        if "PUT" in args:
            self.doc = json.loads(base64.b64decode(json.loads(body)["content"]))
            self.ecrits += 1
            return 0, "{}", ""
        return 0, json.dumps({"sha": "x", "content": base64.b64encode(json.dumps(self.doc).encode()).decode()}), ""

    def video(self, brut):
        """Lance vraiment « bim video --fichier … » ; renvoie (id, ce qui s'est passé)."""
        with tempfile.NamedTemporaryFile("w", suffix=".json", encoding="utf-8") as f:
            f.write(brut if isinstance(brut, str) else json.dumps(brut))
            f.flush()
            sortie, argv = io.StringIO(), sys.argv
            sys.argv = ["bim", "video", "--fichier", f.name]
            try:
                with contextlib.redirect_stdout(sortie):
                    bim.main()
            finally:
                sys.argv = argv
        return sortie.getvalue().split(" ", 2)[:2]

    def tache(self, ident="S-0002"):
        l = [t for t in self.doc["tasks"] if (t.get("meta") or {}).get("video", {}).get("id") == ident]
        self.assertEqual(len(l), 1)
        return l[0]

    def cochees(self):
        return [s["title"] for s in self.tache()["subs"] if s["done"]]

    def idee(self, n=0):
        return self.doc["tasks"][0]["meta"]["idees"][n]

    # ---- le parcours

    def test_du_debut_a_la_fin_avec_un_retour(self):
        ident, fait = self.video(etat(0))
        self.assertEqual(fait, "creee")
        for n in (1, 2, 3):
            self.assertEqual(self.video(etat(n)), [ident, "maj"])
            self.assertEqual(self.cochees(), [x for _, x in NOMS["youtube"]][:n])
            self.assertEqual(self.tache()["status"], "todo")
        self.video(etat(1))     # retour au tournage : les étapes d'après se décochent, leurs dates avec
        self.assertEqual(self.cochees(), ["Écriture"])
        self.assertEqual([s.get("doneAt") for s in self.tache()["subs"][1:]], [None] * 3)
        self.assertEqual(self.video(etat(4)), [ident, "maj"])
        t = self.tache()
        self.assertEqual((t["status"], t["doneAt"]), ("done", t["subs"][-1]["doneAt"]))
        self.assertEqual(t["subs"][0]["doneAt"], 1797854400000)     # le jour validé dans Publier : 21/12 à 12 h UTC
        self.video(etat(3))     # une vidéo terminée peut revenir au montage
        self.assertEqual((self.tache()["status"], self.tache()["doneAt"]), ("todo", None))

    def test_rejouer_ne_change_rien(self):
        for brut in (etat(2, idee=IDEE, sous_texte="Une ligne"), etat(4), etat(1, format="short", ident="S-0003", script="LE TEXTE")):
            self.video(brut)
            avant, ecrits = copy.deepcopy(self.doc), self.ecrits
            for _ in range(2):
                self.assertEqual(self.video(brut)[1], "identique")
            self.assertEqual((self.doc, self.ecrits), (avant, ecrits))

    def test_etape_validee_sans_date(self):
        brut = etat(1)
        brut["etapes"][0]["le"] = None
        self.video(brut)
        le = self.tache()["subs"][0]["doneAt"]
        self.assertEqual(self.video(brut)[1], "identique")
        self.assertEqual(self.tache()["subs"][0]["doneAt"], le)

    def test_reecrite_par_le_telephone(self):
        """L'appli range la tâche à sa façon (« archived » à faux, champs vides) : ce n'est pas un changement."""
        self.video(etat(2))
        self.tache().update(archived=False, result="", kind="")
        self.assertEqual(self.video(etat(2))[1], "identique")

    def test_etape_nouvelle_dans_publier(self):
        self.video(etat(2))
        brut = etat(2)
        brut["etapes"].insert(3, {"cle": "musique", "nom": "Musique", "faite": False, "le": None})
        self.video(brut)
        self.assertEqual([s["title"] for s in self.tache()["subs"]][3], "Musique")

    # ---- ce que la tâche porte

    def test_script_seulement_pour_un_short(self):
        self.video(etat(1, script="NE PAS GARDER"))
        self.assertEqual(self.tache()["note"], "")
        self.video(etat(1, format="short", ident="S-0003", script="Le texte du short"))
        self.assertEqual(self.tache("S-0003")["note"], "Le texte du short")

    def test_priorite(self):
        self.video(etat(0, priorite=1))
        self.assertEqual(self.tache()["priority"], 1)
        self.tache()["priority"] = 0        # Marouane la change dans Bim : elle reste
        self.video(etat(1, priorite=1))
        self.assertEqual(self.tache()["priority"], 0)
        etapes = copy.deepcopy(self.tache()["subs"])
        self.video(etat(1, priorite=3))     # changée dans Publier : elle suit
        self.assertEqual(self.tache()["priority"], 3)
        self.assertEqual(self.tache()["subs"], etapes)      # les points déjà gagnés ne bougent pas

    def test_deux_videos_du_meme_titre(self):
        self.video(etat(0))
        self.video(etat(0, format="short", ident="S-0003"))
        self.assertNotEqual(self.tache()["id"], self.tache("S-0003")["id"])

    # ---- l'idée

    def test_idee_devient_video_puis_revient(self):
        depart = copy.deepcopy(self.idee())
        self.video(etat(0, idee=IDEE))
        self.assertEqual((self.idee()["etat"], self.idee()["video"]), ("faite", "S-0002"))
        self.assertEqual(self.idee(1), {"texte": "Autre idée", "etat": "reserve"})
        self.video(etat(0, idee=IDEE, etat="archive"))
        self.assertEqual(self.idee(), depart)
        self.video(etat(0, idee=IDEE))      # ressortie du rangement
        self.assertEqual(self.idee()["etat"], "faite")

    def test_idee_reste_faite_si_la_video_est_finie(self):
        self.video(etat(4, idee=IDEE))
        self.video(etat(4, idee=IDEE, etat="archive"))
        self.assertEqual(self.idee()["etat"], "faite")

    def test_idee_deja_cochee_a_la_main(self):
        self.idee().update(etat="faite", realiseeLe="2026-12-20")
        avant = copy.deepcopy(self.idee())
        self.video(etat(0, idee=IDEE))
        self.video(etat(0, idee=IDEE, etat="archive"))
        self.assertEqual(self.idee(), avant)

    # ---- rangée, supprimée

    def test_rangee_garde_ses_points_et_quitte_la_liste(self):
        self.video(etat(2))
        self.video(etat(2, etat="archive"))
        self.assertEqual((self.tache()["status"], self.cochees()), ("dropped", ["Écriture", "Tournage"]))
        self.video(etat(2))
        self.assertEqual(self.tache()["status"], "todo")

    def test_rangee_une_fois_finie(self):
        self.video(etat(4))
        self.video(etat(4, etat="archive"))
        self.assertEqual((self.tache()["status"], self.tache()["archived"]), ("done", True))

    def test_rangee_sans_avoir_jamais_ete_la(self):
        self.assertEqual(self.video(etat(0, etat="archive")), ["-", "absente"])
        self.assertEqual(self.ecrits, 0)

    def test_supprimee_a_la_main_pas_recreee(self):
        ident, _ = self.video(etat(1))
        self.tache()["deleted"] = True
        avant = copy.deepcopy(self.doc)
        self.assertEqual(self.video(etat(2)), [ident, "supprimee"])
        self.assertEqual(self.doc, avant)

    # ---- ce qui échoue le dit

    def test_erreurs_lisibles(self):
        sans = lambda k: {x: y for x, y in etat(0).items() if x != k}
        for brut, mot in (("{", "JSON"), ("[]", "objet"), (sans("id"), "« id »"), (sans("titre"), "« titre »"),
                          (sans("etat"), "« etat »"), (sans("etapes"), "étapes"), ({**etat(0), "format": "reel"}, "format"),
                          (etat(0, priorite=7), "priorité"), (etat(0, priorite="haute"), "priorité"),
                          ({**etat(0), "etapes": [{"nom": "Écriture"}]}, "faite"),
                          ({**etat(1), "etapes": [{"nom": "Écriture", "faite": True, "le": "hier"}]}, "date"),
                          ({**etat(0), "etapes": etat(0)["etapes"][:1] * 2}, "même nom")):
            with self.assertRaises(SystemExit) as e:
                self.video(brut)
            self.assertIn(mot, str(e.exception.code))
        self.assertEqual(self.ecrits, 0)

    def test_panne_du_depot(self):
        self.panne = "HTTP 500"
        with self.assertRaises(SystemExit) as e:
            self.video(etat(0))
        self.assertIn("HTTP 500", str(e.exception.code))

    def test_bim_done_refuse_une_video(self):
        ident, _ = self.video(etat(1))
        argv, sys.argv = sys.argv, ["bim", "done", ident]
        try:
            with self.assertRaises(SystemExit) as e:
                bim.main()
        finally:
            sys.argv = argv
        self.assertIn("suit Publier", str(e.exception.code))
        self.assertEqual(self.tache()["status"], "todo")

    # ---- les données relues par le téléphone et le bureau

    def test_donnees_partagees(self):
        self.video(etat(2, idee=IDEE, sous_texte="Le pilote de la chaîne"))
        self.video(etat(2, ident="S-0003", format="short", titre="Après bonjour, je dis quoi ?", script="Le texte du short"))
        self.video(etat(1, ident="S-0004", titre="Rangée en route"))
        self.video(etat(1, ident="S-0004", titre="Rangée en route", etat="archive"))
        doc = copy.deepcopy(self.doc)
        for i, t in enumerate(doc["tasks"]):        # ce qui dépend du moment de l'essai
            t.update(id=f"t{i}", createdAt=1, updatedAt=5)
            if t["meta"].get("video"):
                t["meta"]["video"]["maj"] = 5
        fichier = ICI / "video.json"
        if "--ecrire" in sys.argv or not fichier.exists():
            fichier.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        self.assertEqual(doc, json.loads(fichier.read_text(encoding="utf-8")))


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
