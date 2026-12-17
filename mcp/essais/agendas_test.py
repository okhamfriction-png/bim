"""Essais de la lecture des agendas Google : /usr/bin/python3 mcp/essais/agendas_test.py"""
import datetime
import json
import os
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "agent"))
import agendas as A  # noqa: E402

JOUR = datetime.date(2026, 12, 17)
URL = "https://calendar.google.com/calendar/ical/moi%40exemple.fr/private-abc123/basic.ics"


def ics(*evs):
    corps = "\r\n".join("BEGIN:VEVENT\r\n" + e.strip().replace("\n", "\r\n") + "\r\nEND:VEVENT" for e in evs)
    return f"BEGIN:VCALENDAR\r\nX-WR-CALNAME:Moi\r\nX-WR-TIMEZONE:Europe/Paris\r\n{corps}\r\nEND:VCALENDAR\r\n"


def lus(*evs):
    return A.lire("x", "moi@exemple.fr", ics(*evs), JOUR)[1]


class Essais(unittest.TestCase):
    def test_un_entretien_a_l_heure_de_paris(self):
        r = lus("UID:1\nDTSTART:20261218T130000Z\nDTEND:20261218T134500Z\nSUMMARY:Entretien\\, ESN\nLOCATION:12 rue X\n"
                "DESCRIPTION:Lien https://meet.google.com/abc-defg-hij\\nMerci\nBEGIN:VALARM\nDESCRIPTION:non\nEND:VALARM")
        self.assertEqual(r, [{"a": "x", "d": "2026-12-18", "s": 14 * 60, "e": 14 * 60 + 45, "t": "Entretien, ESN", "u": "1",
                              "l": "12 rue X", "v": "https://meet.google.com/abc-defg-hij"}])

    def test_ligne_coupee(self):
        self.assertEqual(lus("UID:1\nDTSTART:20261218T130000Z\nSUMMARY:Un titre tr\n ès long")[0]["t"], "Un titre très long")

    def test_journee_entiere_sur_deux_jours(self):
        r = lus("UID:1\nDTSTART;VALUE=DATE:20261224\nDTEND;VALUE=DATE:20261226\nSUMMARY:Congés")
        self.assertEqual([(x["d"], x["j"]) for x in r], [("2026-12-24", True), ("2026-12-25", True)])

    def test_un_evenement_qui_passe_minuit(self):
        r = lus("UID:1\nDTSTART;TZID=Europe/Paris:20261218T220000\nDTEND;TZID=Europe/Paris:20261219T010000\nSUMMARY:Soirée")
        self.assertEqual([(x["d"], x["s"], x["e"]) for x in r], [("2026-12-18", 1320, 1440), ("2026-12-19", 0, 60)])

    def test_serie_avec_une_absence_et_un_passage_deplace(self):
        r = lus("UID:s\nDTSTART;TZID=Europe/Paris:20261201T090000\nDTEND;TZID=Europe/Paris:20261201T093000\n"
                "RRULE:FREQ=WEEKLY;BYDAY=TU;UNTIL=20270105T225959Z\nEXDATE;TZID=Europe/Paris:20261222T090000\nSUMMARY:Point",
                "UID:s\nRECURRENCE-ID;TZID=Europe/Paris:20261229T090000\nDTSTART;TZID=Europe/Paris:20261230T110000\n"
                "DTEND;TZID=Europe/Paris:20261230T113000\nSUMMARY:Point décalé")
        self.assertEqual([(x["d"], x["s"], x["t"]) for x in sorted(r, key=lambda x: x["d"])], [
            ("2026-12-01", 540, "Point"), ("2026-12-08", 540, "Point"), ("2026-12-15", 540, "Point"),
            ("2026-12-30", 660, "Point décalé"), ("2027-01-05", 540, "Point")])

    def test_l_heure_tient_au_changement_d_heure(self):
        r = lus("UID:s\nDTSTART;TZID=Europe/Paris:20260901T090000\nDTEND;TZID=Europe/Paris:20260901T100000\n"
                "RRULE:FREQ=MONTHLY;BYDAY=1TU\nSUMMARY:Mensuel")
        self.assertEqual({x["s"] for x in r}, {540})
        self.assertIn("2027-04-06", [x["d"] for x in r])

    def test_anniversaire_chaque_annee(self):
        r = lus("UID:s\nDTSTART;VALUE=DATE:20200110\nDTEND;VALUE=DATE:20200111\nRRULE:FREQ=YEARLY\nSUMMARY:Anniversaire")
        self.assertEqual([x["d"] for x in r], ["2027-01-10"])

    def test_annule_ou_refuse_n_apparait_pas(self):
        self.assertEqual(lus("UID:1\nDTSTART:20261218T130000Z\nSTATUS:CANCELLED\nSUMMARY:X",
                             "UID:2\nDTSTART:20261218T130000Z\nATTENDEE;CN=\"Moi: ici\";PARTSTAT=DECLINED:mailto:moi@exemple.fr\nSUMMARY:Y"), [])

    def test_un_agenda_en_panne_garde_ses_evenements(self):
        bon = [{"id": "x", "url": URL}]
        un = A.relever(bon, {}, JOUR, lambda u: ics("UID:1\nDTSTART:20261218T130000Z\nSUMMARY:A"))
        self.assertEqual((un["agendas"], len(un["items"])), ({"x": {"ok": True, "nom": "Moi"}}, 1))

        def panne(u):
            raise OSError(u)
        deux = A.relever(bon, un, JOUR, panne)
        self.assertEqual(deux["items"], un["items"])
        self.assertFalse(deux["agendas"]["x"]["ok"])
        self.assertNotIn("private", str(deux))
        self.assertEqual(A.relever([{**bon[0], "deleted": True}], un, JOUR, panne)["items"], [])

    def test_seules_les_adresses_de_google_sont_lues(self):
        def non(u):
            raise AssertionError("ne doit pas être appelé")
        for u in ("http://calendar.google.com/calendar/ical/a/public/basic.ics", "https://ailleurs.fr/calendar/ical/a/public/basic.ics", ""):
            self.assertFalse(A.relever([{"id": "x", "url": u}], {}, JOUR, non)["agendas"]["x"]["ok"])

    def test_de_quoi_retrouver_un_evenement(self):
        r = lus("UID:s\nDTSTART;TZID=Europe/Paris:20261218T220000\nDTEND;TZID=Europe/Paris:20261219T010000\n"
                "RRULE:FREQ=DAILY;COUNT=1\nSUMMARY:Soirée\nORGANIZER:mailto:autre@exemple.fr")
        self.assertEqual([(x["u"], x["o"], x["i"], x["w"]) for x in r],
                         [("s", "2026-12-18T21:00:00+00:00", 2, ["2026-12-18", 1320, "2026-12-19", 60])] * 2)
        r = lus("UID:1\nDTSTART:20261218T130000Z\nORGANIZER:mailto:moi@exemple.fr\n"
                "ATTENDEE;PARTSTAT=ACCEPTED:mailto:moi@exemple.fr\nATTENDEE:mailto:ami@exemple.fr\nSUMMARY:A")
        self.assertEqual((r[0]["i"], "o" in r[0]), (1, False))


def range_(items):
    return sorted(items, key=lambda x: (x["d"], x["s"], x["t"], x["a"]))


class Gestes(unittest.TestCase):
    """Ce qu'il change depuis Bim, jusqu'à Google et retour."""
    MS = 1_800_000_000_000
    AG = [{"id": "x", "url": URL}]
    EV = {"t": "Test", "d": "2026-12-18", "s": 870, "f": "2026-12-18", "e": 930}

    def setUp(self):
        self.vus, self.gardes = [], []

    def outil(self, rep):
        def f(demande):
            self.vus.append(demande)
            return rep
        return f

    def tour(self, etat, gestes, rep, ics_, ms=None, ancien=None):
        ms = ms or self.MS
        A.executer(self.AG, ancien or {}, gestes, etat, ms, self.outil(rep), lambda e: self.gardes.append(json.dumps(e)))
        return A.recouvrir(A.relever(self.AG, ancien or {}, JOUR, lambda u: ics_), etat, ms)

    def ajout(self, **k):
        return {"id": "g", "at": self.MS, "op": "ajout", "a": "x", "ev": self.EV, **k}

    def test_les_memes_regles_partout(self):
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "gestes.json")) as f:
            for c in json.load(f):
                with self.subTest(c["nom"]):
                    self.assertEqual(range_(A.appliquer(c["items"], c["geste"])), range_(c["attendu"]))
                    self.assertTrue(A.valide({**c["geste"], "at": 1}))

    def test_un_ajout_se_voit_tout_de_suite_et_ne_part_qu_une_fois(self):
        etat, ok = {}, {"acces": "complet", "agendas": {"x": True}, "gestes": {"g": {"ok": True, "u": "neuf"}}}
        un = self.tour(etat, [self.ajout()], ok, ics())
        self.assertEqual([(x["t"], x["u"]) for x in un["items"]], [("Test", "neuf")])
        self.assertEqual((un["gestes"], un["agendas"]["x"]["ecrit"]), ({"g": {"ok": True}}, True))
        self.assertIn('"g"', self.gardes[0])
        # Au tour suivant, Google le montre : une seule ligne, et l'outil n'est pas rappelé.
        vu = ics("UID:neuf\nDTSTART:20261218T133000Z\nDTEND:20261218T143000Z\nSUMMARY:Test")
        deux = self.tour(etat, [self.ajout()], ok, vu, self.MS + 60_000)
        self.assertEqual((len(deux["items"]), len(self.vus)), (1, 1))
        # Supprimé ensuite dans Google : Bim ne le fait pas revenir.
        self.assertEqual(self.tour(etat, [], ok, ics(), self.MS + 120_000)["items"], [])

    def test_google_ne_suit_pas(self):
        etat, ok = {}, {"acces": "complet", "agendas": {"x": True}, "gestes": {"g": {"ok": True, "u": "neuf"}}}
        self.tour(etat, [self.ajout()], ok, ics())
        r = self.tour(etat, [], ok, ics(), self.MS + 11 * 60_000)
        self.assertEqual((r["items"], r["gestes"]["g"]["ok"], r["gestes"]["g"]["t"]), ([], False, "Test"))

    def test_sans_autorisation_on_le_dit(self):
        r = self.tour({}, [self.ajout()], {"acces": "jamais", "agendas": {}, "gestes": {}}, ics())
        self.assertEqual((r["items"], r["gestes"]["g"]["erreur"]), ([], A.SANS_ACCES))
        self.assertNotIn("ecrit", r["agendas"]["x"])

    def test_introuvable_on_reessaie_dix_minutes(self):
        etat, non = {}, {"acces": "complet", "agendas": {"x": True}, "gestes": {"g": {"ok": False, "introuvable": True}}}
        g = {"id": "g", "at": self.MS, "op": "suppr", "a": "x", "u": "1", "d": "2026-12-18", "t": "Test"}
        self.assertEqual(self.tour(etat, [g], non, ics())["gestes"], {})
        self.assertEqual(self.tour(etat, [g], non, ics(), self.MS + 11 * 60_000)["gestes"]["g"]["erreur"],
                         "Introuvable dans le Calendrier du Mac")

    def test_deux_changements_de_suite(self):
        etat = {}
        avant = ics("UID:1\nDTSTART:20261218T130000Z\nDTEND:20261218T140000Z\nSUMMARY:A")
        g = [{"id": f"g{i}", "at": self.MS + i, "op": "modif", "a": "x", "u": "1", "d": "2026-12-18", "ev": {**self.EV, "t": t}}
             for i, t in enumerate("BC")]
        rep = {"acces": "complet", "agendas": {"x": True}, "gestes": {"g0": {"ok": True}, "g1": {"ok": True}}}
        self.assertEqual([x["t"] for x in self.tour(etat, g, rep, avant)["items"]], ["C"])
        apres = ics("UID:1\nDTSTART:20261218T133000Z\nDTEND:20261218T143000Z\nSUMMARY:C")
        fin = self.tour(etat, [], rep, apres, self.MS + 20 * 60_000)
        self.assertEqual(([x["t"] for x in fin["items"]], [g["ok"] for g in fin["gestes"].values()]), (["C"], [True, True]))

    def test_les_suivants_sans_doublon(self):
        # Google coupe la série en deux temps : lu entre les deux, il montre l'ancienne et la nouvelle.
        serie = "UID:1\nDTSTART:20261218T090000Z\nDTEND:20261218T100000Z\nRRULE:FREQ=WEEKLY;COUNT=%d\nSUMMARY:A"
        neuve = "UID:2\nDTSTART:20261225T110000Z\nDTEND:20261225T120000Z\nRRULE:FREQ=WEEKLY;COUNT=2\nSUMMARY:B"
        g = {"id": "g", "at": self.MS, "op": "modif", "a": "x", "u": "1", "o": "2026-12-25T09:00:00+00:00", "q": "suite",
             "d": "2026-12-25", "ev": {"t": "B", "l": "", "d": "2026-12-25", "s": 720, "f": "2026-12-25", "e": 780}}
        rep, etat = {"acces": "complet", "agendas": {"x": True}, "gestes": {"g": {"ok": True}}}, {}
        but = [("2026-12-18", "A"), ("2026-12-25", "B"), ("2027-01-01", "B")]
        for n, flux in enumerate([ics(serie % 3), ics(serie % 3, neuve), ics(serie % 1, neuve)]):
            r = self.tour(etat, [g], rep, flux, self.MS + n * 60_000)
            self.assertEqual([(x["d"], x["t"]) for x in r["items"]], but, n)
            # Tant que Google n'a pas donné le nouvel identifiant, ces passages ne se modifient pas.
            self.assertEqual([x.get("u") for x in r["items"]], ["1", None, None] if n == 0 else ["1", "2", "2"])

    def test_une_demande_abimee_ou_trop_vieille_ne_part_pas(self):
        mal = [{"id": "a"}, self.ajout(id="b", ev={**self.EV, "t": " "}), self.ajout(id="c", at=self.MS - 8 * A.JOUR_MS),
               self.ajout(id="d", a="ailleurs"),
               self.ajout(id="oublié", at=self.MS - 15 * A.JOUR_MS), self.ajout(id="e", ev={**self.EV, "f": "2026-12-17"}), "rien"]
        r = self.tour({}, mal, {"acces": "complet", "agendas": {"x": True}, "gestes": {}}, ics())
        self.assertEqual({i: g["ok"] for i, g in r["gestes"].items()}, dict.fromkeys("abcde", False))
        self.assertEqual(self.vus[0]["gestes"], [])


if __name__ == "__main__":
    unittest.main()
