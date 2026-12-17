#!/usr/bin/env python3
"""Tient les agendas Google de Marouane et Bim d'accord, dans les deux sens.

Lancé chaque minute par launchd (agent/installer-agendas.sh). Un navigateur n'a pas le droit de
lire ces adresses lui-même : c'est ce Mac qui le fait, une fois pour tous les appareils.

- `agendas.json` (écrit par l'appli, Réglages → Agendas Google) : un article par agenda, avec son
  « adresse secrète au format iCal ». Cette adresse donne accès à l'agenda : elle reste dans le
  dépôt privé, et n'est jamais écrite dans un journal.
- `google.json` (écrit ici seulement) : les événements, un par jour touché, et où en est chaque
  agenda. Réécrit seulement quand quelque chose a changé.
- `gestes.json` (écrit par l'appli) : ce qu'il veut ajouter, modifier ou supprimer. Les adresses ne
  savent que lire : c'est l'outil « Bim Agenda » (agent/bim-agenda.swift) qui l'écrit dans le
  Calendrier de ce Mac, où ses comptes Google sont ajoutés. La réponse part dans `google.json`.

Un geste n'est fait qu'une fois : ce Mac garde la liste de ceux qu'il a déjà exécutés.
"""
import datetime
import importlib.machinery
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from zoneinfo import ZoneInfo

from dateutil.rrule import rrulestr

ICI = os.path.dirname(os.path.abspath(__file__))
DEPOT = os.path.abspath(os.path.join(ICI, "..", ".."))
PARIS = ZoneInfo("Europe/Paris")
AVANT, APRES = 31, 180  # jours gardés derrière et devant aujourd'hui
ADRESSE = re.compile(r"^https://calendar\.google\.com/calendar/ical/([^/]+)/(?:private-[0-9a-zA-Z]+|public)/basic\.ics$")
CHEZ_LUI = os.path.expanduser("~/Library/Application Support/Bim")
ETAT = os.path.join(CHEZ_LUI, "agendas.json")  # les gestes déjà faits, et ce que le Mac peut écrire
OUTIL = os.path.join(CHEZ_LUI, "Bim Agenda.app")
MINUTE, JOUR_MS = 60_000, 86_400_000
PATIENCE = 10 * MINUTE  # le temps laissé à Google pour montrer un changement
VISIO = re.compile(r"https://(?:meet\.google\.com|[\w.-]*zoom\.us|teams\.(?:microsoft|live)\.com)/[^\s<>\"\\]+")


def lignes(texte):
    """Les lignes d'un fichier iCal, recollées : une ligne qui commence par un blanc suit la précédente."""
    out = []
    for l in texte.replace("\r\n", "\n").split("\n"):
        if l[:1] in (" ", "\t") and out:
            out[-1] += l[1:]
        elif l:
            out.append(l)
    return out


def propriete(ligne):
    """« DTSTART;TZID=Europe/Paris:2026… » → (nom, paramètres, valeur). Un « : » entre guillemets ne coupe pas."""
    m = re.match(r'^([\w-]+)((?:;[\w-]+=(?:"[^"]*"|[^;:"]*)(?:,(?:"[^"]*"|[^;:"]*))*)*):(.*)$', ligne, re.S)
    if not m:
        return "", {}, ""
    params = {k.upper(): v.strip('"') for k, v in re.findall(r';([\w-]+)=("[^"]*"|[^;:]*)', m.group(2))}
    return m.group(1).upper(), params, m.group(3)


def clair(s):
    return re.sub(r"\\([\;,nN])", lambda m: "\n" if m.group(1) in "nN" else m.group(1), s).strip()


def quand(params, v, zone):
    """Une date (journée entière) ou un instant, à l'heure de son fuseau."""
    if params.get("VALUE") == "DATE" or re.fullmatch(r"\d{8}", v):
        return datetime.datetime.strptime(v[:8], "%Y%m%d").date()
    d = datetime.datetime.strptime(v[:15], "%Y%m%dT%H%M%S")
    if v.endswith("Z"):
        return d.replace(tzinfo=datetime.timezone.utc)
    try:
        return d.replace(tzinfo=ZoneInfo(params["TZID"])) if "TZID" in params else d.replace(tzinfo=zone)
    except Exception:  # fuseau inconnu de ce Mac
        return d.replace(tzinfo=zone)


def duree(v):
    m = re.fullmatch(r"([+-]?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", v)
    if not m:
        return datetime.timedelta(0)
    s, j, h, mi, sec = (int(x or 0) for x in m.groups()[1:])
    return datetime.timedelta(weeks=s, days=j, hours=h, minutes=mi, seconds=sec)


def evenements(texte):
    """(nom de l'agenda, événements bruts) d'un fichier iCal."""
    nom, zone, out, ev, dedans = "", PARIS, [], None, 0
    for l in lignes(texte):
        k, p, v = propriete(l)
        if k == "BEGIN":
            if v == "VEVENT":
                ev = {"exdates": [], "rdates": [], "participants": []}
            elif ev is not None:
                dedans += 1  # une alarme, dans l'événement : on la saute
        elif k == "END":
            if v == "VEVENT" and ev is not None:
                if "debut" in ev:
                    out.append(ev)
                ev = None
            elif ev is not None:
                dedans -= 1
        elif ev is None:
            if k == "X-WR-CALNAME":
                nom = clair(v)
            elif k == "X-WR-TIMEZONE":
                try:
                    zone = ZoneInfo(v)
                except Exception:
                    pass
        elif dedans:
            continue
        elif k == "DTSTART":
            ev["debut"] = quand(p, v, zone)
        elif k == "DTEND":
            ev["fin"] = quand(p, v, zone)
        elif k == "DURATION":
            ev["duree"] = duree(v)
        elif k == "RRULE":
            ev["regle"] = v
        elif k in ("EXDATE", "RDATE"):
            ev["exdates" if k == "EXDATE" else "rdates"] += [quand(p, x, zone) for x in v.split(",") if x]
        elif k == "RECURRENCE-ID":
            ev["remplace"] = quand(p, v, zone)
        elif k == "ORGANIZER":
            ev["organisateur"] = v.lower().replace("mailto:", "")
        elif k == "ATTENDEE":
            ev["participants"].append((v.lower().replace("mailto:", ""), p.get("PARTSTAT", "")))
        elif k in ("UID", "STATUS"):
            ev[k.lower()] = v
        elif k in ("SUMMARY", "LOCATION", "DESCRIPTION", "X-GOOGLE-CONFERENCE"):
            ev[k.lower()] = clair(v)
    return nom, out


def instant(d):
    """De quoi comparer deux débuts, qu'ils soient des dates ou des instants."""
    return d.astimezone(datetime.timezone.utc).isoformat() if isinstance(d, datetime.datetime) else d.isoformat()


def passages(ev, depuis, jusque):
    """Les débuts d'un événement entre deux jours, ses répétitions comprises."""
    debut = ev["debut"]
    if "regle" not in ev and not ev["rdates"]:
        return [debut]
    entier = not isinstance(debut, datetime.datetime)
    base = datetime.datetime.combine(debut, datetime.time()) if entier else debut
    out = [debut]
    if "regle" in ev:
        regle = ev["regle"]
        if entier:  # une journée entière se répète sans fuseau, sa fin aussi
            regle = re.sub(r"UNTIL=(\d{8})(T\d{6}Z?)?", r"UNTIL=\1", regle)
        else:  # la fin d'une série à l'heure se dit en temps universel
            regle = re.sub(r"UNTIL=(\d{8})(?=;|$)", r"UNTIL=\1T235959Z", regle)
            regle = re.sub(r"UNTIL=(\d{8}T\d{6})(?=;|$)", r"UNTIL=\1Z", regle)
        a = datetime.datetime.combine(depuis, datetime.time())
        b = datetime.datetime.combine(jusque, datetime.time())
        if not entier:
            a, b = a.replace(tzinfo=PARIS), b.replace(tzinfo=PARIS)
        out = [d.date() if entier else d for d in rrulestr(regle, dtstart=base).between(a, b, inc=True)]
    sauf = {instant(x) for x in ev["exdates"]}
    vus = {}
    for d in out + ev["rdates"]:
        if instant(d) not in sauf:
            vus[instant(d)] = d
    return list(vus.values())


def par_jour(debut, long):
    """Un passage, découpé jour par jour à l'heure de Paris : (jour, minute de début, minute de fin, journée entière)."""
    if not isinstance(debut, datetime.datetime):
        for i in range(max(1, long.days)):
            yield debut + datetime.timedelta(days=i), 0, 1440, True
        return
    a = debut.astimezone(PARIS)
    b = (debut.astimezone(datetime.timezone.utc) + long).astimezone(PARIS)
    j = a.date()
    while j <= b.date():
        s = a.hour * 60 + a.minute if j == a.date() else 0
        e = b.hour * 60 + b.minute if j == b.date() else 1440
        if e > s or j == a.date():
            yield j, s, max(e, s), s == 0 and e == 1440
        j += datetime.timedelta(days=1)


def invites(ev, compte):
    """0 : personne d'autre ; 1 : il a invité du monde ; 2 : quelqu'un d'autre organise."""
    qui = ev.get("organisateur", "")
    if qui and qui != compte and not qui.startswith("unknownorganizer@"):
        return 2
    return 1 if any(p != compte for p, _ in ev["participants"]) else 0


def lire(ident, compte, texte, aujourdhui):
    """Le contenu d'un agenda → (son nom, ses articles pour google.json)."""
    depuis = aujourdhui - datetime.timedelta(days=AVANT)
    jusque = aujourdhui + datetime.timedelta(days=APRES)
    nom, evs = evenements(texte)
    series = {e.get("uid") for e in evs if "regle" in e or e["rdates"]}
    # Un passage déplacé ou annulé à part remplace celui de la série.
    remplaces = {(e.get("uid"), instant(e["remplace"])) for e in evs if "remplace" in e}
    out = []
    for e in evs:
        if e.get("status") == "CANCELLED" or (compte.lower(), "DECLINED") in e["participants"]:
            continue
        entier = not isinstance(e["debut"], datetime.datetime)
        if "fin" in e:
            long = (e["fin"] - e["debut"]) if entier else (
                e["fin"].astimezone(datetime.timezone.utc) - e["debut"].astimezone(datetime.timezone.utc))
        else:
            long = e.get("duree", datetime.timedelta(days=1 if entier else 0))
        try:
            debuts = passages(e, depuis - long, jusque)
        except (ValueError, TypeError):  # règle illisible : au moins le premier jour
            debuts = [e["debut"]]
        visio = e.get("x-google-conference") or next(
            iter(VISIO.findall(f"{e.get('location', '')} {e.get('description', '')}")), "")
        monde = invites(e, compte.lower())
        for d in debuts:
            if "remplace" not in e and (e.get("uid"), instant(d)) in remplaces:
                continue
            parts = list(par_jour(d, long))
            for jour, s, f, plein in parts:
                if not depuis <= jour <= jusque:
                    continue
                a = {"a": ident, "d": jour.isoformat(), "s": s, "e": f, "t": e.get("summary") or "Occupé"}
                if plein:
                    a["j"] = True
                # De quoi le retrouver : son identifiant, et dans une série, quel passage.
                if e.get("uid"):
                    a["u"] = e["uid"]
                if e.get("uid") in series:
                    a["o"] = instant(e.get("remplace", d))
                if monde:
                    a["i"] = monde
                if len(parts) > 1:  # d'un jour à l'autre : où il commence et finit vraiment
                    a["w"] = [parts[0][0].isoformat(), parts[0][1], parts[-1][0].isoformat(), parts[-1][2]]
                if not entier and plein:  # un jour plein au milieu d'un événement à l'heure
                    a["h"] = True
                if e.get("location"):
                    a["l"] = e["location"][:200]
                if visio.startswith("https://"):
                    a["v"] = visio[:500]
                out.append(a)
    return nom, out


class MemeHote(urllib.request.HTTPRedirectHandler):
    """Ne suit pas une redirection hors de Google Agenda : l'adresse secrète n'en sort pas."""
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if urllib.parse.urlsplit(newurl)[:2] != ("https", "calendar.google.com"):
            return None
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def telecharger(url):
    req = urllib.request.Request(url, headers={"User-Agent": "bim"})
    with urllib.request.build_opener(MemeHote).open(req, timeout=30) as r:
        return r.read(20_000_000).decode("utf-8", "replace")


def relever(agendas, ancien, aujourdhui, telecharger=telecharger):
    """Le nouveau contenu de google.json. Un agenda qui ne répond pas garde ses événements d'avant."""
    etats, items = {}, []
    for ag in sorted((a for a in agendas if not a.get("deleted")), key=lambda a: a["id"]):
        ident, url = ag["id"], str(ag.get("url") or "")
        m = ADRESSE.match(url)
        try:
            if not m:
                raise ValueError("Adresse non reconnue")
            nom, lus = lire(ident, urllib.parse.unquote(m.group(1)), telecharger(url), aujourdhui)
            etats[ident] = {"ok": True, "nom": nom}
        except Exception as e:  # sans l'adresse, jamais : elle ouvre l'agenda
            code = getattr(e, "code", None)
            dit = ("Google ne reconnaît plus cette adresse" if code in (401, 403, 404)
                   else "Adresse non reconnue" if isinstance(e, ValueError) and not m
                   else "Agenda illisible pour l'instant")
            etats[ident] = {"ok": False, "erreur": dit}
            avant = (ancien.get("agendas") or {}).get(ident) or {}
            if avant.get("nom"):
                etats[ident]["nom"] = avant["nom"]
            lus = [x for x in ancien.get("items") or [] if x.get("a") == ident]
        items += lus
    items.sort(key=lambda x: (x["d"], x["s"], x["e"], x["t"], x["a"]))
    return {"v": 1, "agendas": etats, "items": items}


# --- Les gestes : ce qu'il change depuis Bim ---

def jours(d, n):
    return (datetime.date.fromisoformat(d) + datetime.timedelta(days=n)).isoformat()


def ecart(a, b):
    return (datetime.date.fromisoformat(b) - datetime.date.fromisoformat(a)).days


def morceaux(ev, base):
    """Un événement {t, l, j, d, s, f, e} (du jour d au jour f, compris) → ses articles, un par jour."""
    n = max(0, ecart(ev["d"], ev["f"]))
    if not ev.get("j") and n and ev["e"] == 0:  # finit à minuit : rien le dernier jour
        n, fin = n - 1, 1440
    else:
        fin = ev["e"]
    out = []
    for i in range(n + 1):
        s = 0 if ev.get("j") or i else ev["s"]
        e = 1440 if ev.get("j") or i < n else fin
        x = {**base, "d": jours(ev["d"], i), "s": s, "e": e, "t": ev["t"]}
        if s == 0 and e == 1440:
            x["j"] = True
            if not ev.get("j"):
                x["h"] = True
        if ev.get("l"):
            x["l"] = ev["l"]
        if n:
            x["w"] = [ev["d"], 0 if ev.get("j") else ev["s"], jours(ev["d"], n), 1440 if ev.get("j") else fin]
        out.append(x)
    return out


def vise(x, g):
    """Cet article est-il celui que le geste touche ? « suite » : ce passage et tous les suivants."""
    if x["a"] != g["a"] or x.get("u") != g.get("u"):
        return False
    return x.get("o", "") >= g["o"] if g.get("q") == "suite" and g.get("o") else x.get("o") == g.get("o")


def appliquer(items, g):
    """Les articles tels qu'ils seront une fois le geste fait. Même règle que lib/gestes.dart et
    bureau/src/lib/gestes.js : les trois lisent les essais de mcp/essais/gestes.json."""
    if g["op"] == "ajout":
        return items + morceaux(g["ev"], {"a": g["a"], "u": g.get("u") or "geste-" + g["id"]})
    reste = [x for x in items if not vise(x, g)]
    if g["op"] == "suppr":
        return reste
    ev, passages_vus = g["ev"], {}
    for x in items:
        if vise(x, g):
            passages_vus.setdefault(x.get("o"), x)
    decale = ecart(g["d"], ev["d"])  # la série entière bouge d'autant
    for x in passages_vus.values():
        debut = x["w"][0] if x.get("w") else x["d"]
        d = jours(debut, decale) if g.get("q") == "suite" else ev["d"]
        base = {k: x[k] for k in ("a", "u", "o", "i", "v") if k in x}
        reste += morceaux({**ev, "d": d, "f": jours(d, ecart(ev["d"], ev["f"]))}, base)
    return reste


def visible(items, f):
    """Google montre-t-il déjà ce geste ?"""
    g = f["geste"]
    if g["op"] == "suppr":
        return not any(vise(x, g) for x in items)
    but = morceaux(g["ev"], {"a": g["a"]})[0]
    pareil = [x for x in items if x["a"] == g["a"] and all(x.get(k) == but.get(k) for k in "tdse")
              and x.get("l", "") == but.get("l", "")[:200]]
    if g["op"] == "ajout":
        return bool(pareil) or any(x["a"] == g["a"] and f.get("u") and x.get("u") == f["u"] for x in items)
    vieux = [x for x in items if vise(x, {**g, "q": "seul"}) and x not in pareil and not x.get("w")]
    return bool(pareil) and not vieux


def valide(g):
    """Un geste bien formé : ce fichier est écrit par plusieurs appareils, on ne devine rien."""
    try:
        ok = (isinstance(g["id"], str) and isinstance(g["a"], str) and g["op"] in ("ajout", "modif", "suppr")
              and isinstance(g["at"], int))
        if g["op"] != "ajout":
            datetime.date.fromisoformat(g["d"])
            ok = ok and bool(g["u"])
        if g["op"] != "suppr":
            ev = g["ev"]
            n = ecart(ev["d"], ev["f"])
            ok = ok and bool(ev["t"].strip()) and 0 <= n <= 366
            ok = ok and (ev.get("j") or (0 <= ev["s"] < 1440 and 0 <= ev["e"] <= 1440 and n * 1440 + ev["e"] >= ev["s"]))
        return bool(ok)
    except (KeyError, TypeError, ValueError, AttributeError):
        return False


def outil(demande):
    """Passe par « Bim Agenda », seul à avoir le droit d'écrire dans le Calendrier. None : pas de réponse."""
    if not os.path.isdir(OUTIL):
        return None
    with tempfile.TemporaryDirectory() as d:
        entree, sortie = os.path.join(d, "demande.json"), os.path.join(d, "reponse.json")
        with open(entree, "w") as f:
            json.dump(demande, f)
        try:
            subprocess.run(["/usr/bin/open", "-g", "-n", OUTIL, "--args", entree, sortie], timeout=30,
                           capture_output=True)
            # `open -W` n'attend pas une application aussi brève : on guette sa réponse, écrite d'un coup.
            fin = time.monotonic() + 60
            while not os.path.exists(sortie) and time.monotonic() < fin:
                time.sleep(0.2)
            with open(sortie) as f:
                return json.load(f)
        except (OSError, ValueError, subprocess.TimeoutExpired):
            return None


SANS_ACCES = "Le Mac n'a pas encore le droit d'écrire dans ton Calendrier"


def executer(agendas, ancien, gestes, etat, ms, outil, garder):
    """Fait les gestes en attente, et note ce que ce Mac peut écrire."""
    faits, essais = etat.setdefault("faits", {}), etat.setdefault("essais", {})
    vifs = sorted((a for a in agendas if not a.get("deleted") and ADRESSE.match(str(a.get("url") or ""))),
                  key=lambda a: a["id"])
    attente = []
    for g in gestes:
        if not isinstance(g, dict) or not isinstance(g.get("id"), str) or g["id"] in faits:
            continue
        if isinstance(g.get("at"), int) and ms - g["at"] > 14 * JOUR_MS:
            continue  # un vieux geste resté là, dont la réponse est déjà oubliée
        non = ("Demande incomplète" if not valide(g)
               else "Demande trop ancienne : refais-la si tu y tiens" if ms - g["at"] > 7 * JOUR_MS
               else "Cet agenda n'est plus dans Bim" if g["a"] not in {a["id"] for a in vifs} else "")
        if non:
            faits[g["id"]] = {"ok": False, "erreur": non, "le": ms, "geste": g}
        else:
            attente.append(g)
    ids = [a["id"] for a in vifs]
    age = ms - etat.get("inventaire", 0)
    peut = etat.get("ecrit", {})
    frais = sorted(peut) == ids and age < (30 if all(peut.values()) else 5) * MINUTE
    if not attente and (frais or not ids):
        return
    demande = {"gestes": attente, "agendas": []}
    for a in vifs:
        uids = []
        for x in ancien.get("items") or []:
            if x.get("a") == a["id"] and x.get("u") and x["u"] not in uids and len(uids) < 12:
                uids.append(x["u"])
        demande["agendas"].append({
            "id": a["id"], "compte": urllib.parse.unquote(ADRESSE.match(a["url"]).group(1)), "uids": uids,
            "nom": ((ancien.get("agendas") or {}).get(a["id"]) or {}).get("nom", "")})
    rep = outil(demande)
    etat["inventaire"] = ms
    etat["ecrit"] = {i: bool((rep or {}).get("agendas", {}).get(i)) for i in ids}
    for g in attente:
        r = (rep or {}).get("gestes", {}).get(g["id"])
        if rep is not None and rep.get("acces") != "complet":
            r = {"ok": False, "erreur": SANS_ACCES}
        elif rep is None:
            r = {"ok": False, "erreur": "Le Mac n'a pas répondu : regarde dans Google avant de recommencer"
                 if os.path.isdir(OUTIL) else SANS_ACCES}
        elif r is None or r.get("introuvable"):
            # Le Calendrier du Mac n'a peut-être pas encore reçu l'événement : on réessaie un moment.
            if ms - essais.setdefault(g["id"], ms) < PATIENCE:
                continue
            r = {"ok": False, "erreur": "Introuvable dans le Calendrier du Mac"}
        essais.pop(g["id"], None)
        faits[g["id"]] = {**r, "le": ms, "geste": {**g, **({"u": r["u"]} if r.get("u") and g["op"] == "ajout" else {})}}
    for i in [i for i, f in faits.items() if ms - f["le"] > 30 * JOUR_MS]:
        del faits[i]
    garder(etat)


def patienter(items, g):
    """Les articles à montrer en attendant que Google montre ce geste."""
    if g["op"] != "modif" or g.get("q") != "suite" or not g.get("o"):
        return appliquer(items, g)
    # Changer « les suivants » coupe la série : Google en crée une autre, puis raccourcit l'ancienne.
    # Lu entre les deux, il montre les deux : la nouvelle est déjà la bonne, on retire l'ancienne.
    but = morceaux(g["ev"], {})[0]
    if any(x["a"] == g["a"] and x.get("u") != g["u"] and all(x.get(k) == but.get(k) for k in "tdse") for x in items):
        return appliquer(items, {**g, "op": "suppr"})
    # La nouvelle série aura un autre identifiant : d'ici là, ces passages se regardent sans se modifier.
    vus = [id(x) for x in items]
    return [x if id(x) in vus else {k: v for k, v in x.items() if k not in "uo"} for x in appliquer(items, g)]


def recouvrir(neuf, etat, ms):
    """Montre tout de suite un geste fait, le temps que Google le montre à son tour."""
    items = neuf["items"]
    faits = sorted((etat.get("faits") or {}).values(), key=lambda f: (f["le"], f["geste"].get("at", 0)))
    cible = lambda f: (f["geste"].get("a"), f["geste"].get("u"), f["geste"].get("o"))  # noqa: E731
    for i, f in enumerate(faits):
        if not f.get("ok") or f.get("vu"):
            continue
        apres = any(x.get("ok") and cible(x) == cible(f) for x in faits[i + 1:])
        if apres and (f["geste"]["op"] == "modif" or ms - f["le"] > PATIENCE):
            f["vu"] = True  # un geste plus récent sur le même événement le remplace
            continue
        lu = (neuf["agendas"].get(f["geste"]["a"]) or {}).get("ok")
        if visible(items, f):
            f["vu"] = bool(lu)
        elif lu and ms - f["le"] > PATIENCE:
            f.update(ok=False, erreur="Google n'a pas pris ce changement", le=ms)
        else:
            items = patienter(items, f["geste"])
    items.sort(key=lambda x: (x["d"], x["s"], x["e"], x["t"], x["a"]))
    neuf["items"] = items
    for i, e in neuf["agendas"].items():
        if (etat.get("ecrit") or {}).get(i):
            e["ecrit"] = True
    neuf["gestes"] = {
        i: ({"ok": True} if f.get("ok") else {"ok": False, "erreur": f.get("erreur") or "Refusé", "le": f["le"],
                                              "op": f["geste"].get("op"), "t": titre(f["geste"])})
        for i, f in sorted((etat.get("faits") or {}).items()) if ms - f["le"] < 8 * JOUR_MS}
    return neuf


def titre(g):
    return str((g.get("ev") or {}).get("t") or g.get("t") or "Événement")[:80]


def lire_etat():
    try:
        with open(ETAT) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def garder_etat(etat):
    os.makedirs(CHEZ_LUI, mode=0o700, exist_ok=True)
    with open(ETAT + ".neuf", "w") as f:
        json.dump(etat, f, ensure_ascii=False)
    os.replace(ETAT + ".neuf", ETAT)


def main():
    charge = importlib.machinery.SourceFileLoader("bim_cli", os.path.join(DEPOT, "bin", "bim"))
    bim = importlib.util.module_from_spec(importlib.util.spec_from_loader("bim_cli", charge))
    sys.dont_write_bytecode = True
    charge.exec_module(bim)
    try:
        os.environ["BIM_REPO"] = bim.repo()  # demandé une fois, pas à chaque lecture
        agendas = bim.read("agendas.json").get("items") or []
        ancien = bim.read("google.json")
        if not agendas and not ancien.get("items"):
            return
        gestes = bim.read("gestes.json").get("items") or []
        etat = lire_etat()
        maintenant = datetime.datetime.now(PARIS)
        ms = int(maintenant.timestamp() * 1000)
        executer(agendas, ancien, gestes, etat, ms, outil, garder_etat)
        neuf = recouvrir(relever(agendas, ancien, maintenant.date()), etat, ms)
        garder_etat(etat)
        if neuf == ancien:
            return

        def op(doc):
            doc.clear()
            doc.update(neuf)
        bim.change(op, "bim : agendas Google", "google.json")
    except bim.BimError as e:  # GitHub injoignable : au tour suivant
        print(datetime.datetime.now().isoformat(timespec="seconds"), str(e).splitlines()[0][:200])
        return
    print(maintenant.isoformat(timespec="seconds")[:19], f"{len(neuf['items'])} événements,",
          sum(e["ok"] for e in neuf["agendas"].values()), "agenda(s) lu(s),",
          sum(bool(e.get("ecrit")) for e in neuf["agendas"].values()), "à écrire")


if __name__ == "__main__":
    main()
