"""Préparer une journée depuis une conversation : python3 -B mcp/essais/theme_test.py

Tout se passe sur un faux document en mémoire : jamais sur les vraies tâches.
"""
import contextlib
import datetime
import importlib.machinery
import importlib.util
import io
import pathlib
import sys
import unittest

sys.dont_write_bytecode = True
_l = importlib.machinery.SourceFileLoader("bimcli", str(pathlib.Path(__file__).resolve().parents[2] / "bin" / "bim"))
bim = importlib.util.module_from_spec(importlib.util.spec_from_loader("bimcli", _l))
_l.exec_module(bim)
jour = lambda n: (datetime.date.today() + datetime.timedelta(days=n)).isoformat()


class Themes(unittest.TestCase):
    def setUp(self):
        rep = {"repete": "jours", "jours": [1]}
        self.doc = {"tasks": [
            {"id": "m", "title": "Micro-trottoir", "status": "todo", "updatedAt": 5,
             "meta": {**rep, "formatIdees": "micro", "idees": [{"texte": "La peur\ndu regard", "etat": "reserve"},
                                                               {"texte": "Faite", "etat": "faite"}]}},
            {"id": "j", "title": "Entretien Java", "status": "todo", "updatedAt": 5, "meta": dict(rep)},
            {"id": "s", "title": "Micro à acheter", "status": "todo", "updatedAt": 5, "meta": {}}]}
        bim.read = lambda *a: self.doc
        bim.change = lambda fn, message, name="": fn(self.doc)

    def bim(self, *args):
        sortie, argv = io.StringIO(), sys.argv
        sys.argv = ["bim", "theme", *args]
        try:
            with contextlib.redirect_stdout(sortie):
                bim.main()
        finally:
            sys.argv = argv
        return sortie.getvalue().strip()

    def themes(self, n=0):
        return self.doc["tasks"][n]["meta"].get("themes")

    def test_poser_deplacer_retirer(self):
        self.bim("Micro", "-j", jour(3), "l'argent   au travail")
        self.assertEqual(self.themes(), {jour(3): ["L'argent au travail"]})
        self.assertEqual(self.doc["tasks"][0]["meta"]["idees"][-1], {"texte": "L'argent au travail", "etat": "reserve"})
        self.assertGreater(self.doc["tasks"][0]["updatedAt"], 5)
        self.bim("micro", "-j", jour(5), "L'ARGENT au travail")
        self.assertEqual(self.themes(), {jour(5): ["L'argent au travail"]})
        self.assertIn("Micro-trottoir : L'argent au travail", self.bim())
        self.bim("m", "-j", jour(5), "--retirer")
        self.assertIsNone(self.themes())

    def test_idee_existante_et_tache_sans_idees(self):
        self.bim("micro", "-j", jour(1), "La peur du regard")
        self.assertEqual(self.themes(), {jour(1): ["La peur\ndu regard"]})
        self.assertEqual(len(self.doc["tasks"][0]["meta"]["idees"]), 2)
        self.bim("Entretien", "-j", jour(1), "Kafka", "Spring")
        self.assertEqual(self.themes(1), {jour(1): ["Kafka", "Spring"]})
        self.assertNotIn("idees", self.doc["tasks"][1]["meta"])

    def test_refus(self):
        for args in (["micro", "X"], ["micro", "-j", jour(-1), "X"], ["micro", "-j", jour(1)], ["micro", "-j", jour(1), "faite"],
                     ["micro", "-j", jour(1), "X", "--retirer"], ["inconnue", "-j", jour(1), "X"]):
            with self.assertRaises(SystemExit):
                self.bim(*args)
        self.assertIsNone(self.themes())


if __name__ == "__main__":
    unittest.main()
