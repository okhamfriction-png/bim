// Bim Agenda : le seul outil de Bim qui a le droit d'écrire dans le Calendrier de ce Mac, donc dans
// Google (les comptes ajoutés dans Réglages Système → Comptes Internet). Il ne décide de rien :
// agendas.py lui donne des gestes, il les fait et répond.
//
//   bim-agenda demande.json reponse.json
//   bim-agenda --autoriser reponse.json    demande l'autorisation, une fois
//
// demande : {agendas: [{id, compte, nom, uids}], gestes: [{id, op, a, u, o, q, d, ev}]}
// réponse : {acces: complet | refuse | jamais, agendas: {id: peut écrire}, gestes: {id: {ok, erreur, introuvable, u}}}
import EventKit
import Foundation

typealias Objet = [String: Any]

let paris = TimeZone(identifier: "Europe/Paris")!
let store = EKEventStore()

func accord() -> String {
  switch EKEventStore.authorizationStatus(for: .event) {
  case .fullAccess: return "complet"
  case .notDetermined: return "jamais"
  default: return "refuse"
  }
}

/// « 2026-12-18 », 870 → l'instant, à l'heure du fuseau donné.
func moment(_ jour: String, _ minutes: Int, _ zone: TimeZone) -> Date? {
  let n = jour.split(separator: "-").compactMap { Int($0) }
  guard n.count == 3 else { return nil }
  var cal = Calendar(identifier: .gregorian)
  cal.timeZone = zone
  return cal.date(from: DateComponents(year: n[0], month: n[1], day: n[2] + minutes / 1440,
                                       hour: minutes % 1440 / 60, minute: minutes % 60))
}

/// Le calendrier du Mac qui correspond à un agenda de Bim : celui qui porte les mêmes événements ;
/// à défaut, le seul qui porte son nom.
func calendrier(_ a: Objet) -> EKCalendar? {
  let tous = store.calendars(for: .event)
  let compte = (a["compte"] as? String ?? "").lowercased()
  var voix: [String: Int] = [:]
  for uid in a["uids"] as? [String] ?? [] {
    for c in Set(store.calendarItems(withExternalIdentifier: uid).compactMap { $0.calendar?.calendarIdentifier }) {
      voix[c, default: 0] += 1
    }
  }
  if let max = voix.values.max() {
    let premiers = tous.filter { voix[$0.calendarIdentifier] == max }
    return premiers.first { $0.allowsContentModifications && $0.source.title.lowercased() == compte }
      ?? premiers.first { $0.allowsContentModifications } ?? premiers.first
  }
  for nom in [compte, (a["nom"] as? String ?? "").lowercased()] where !nom.isEmpty {
    let memes = tous.filter { $0.title.lowercased() == nom }
    if memes.count == 1 { return memes[0] }
  }
  return nil
}

/// L'événement visé ; dans une série, le passage dont le début d'origine est `o`.
func trouver(_ g: Objet, _ cal: EKCalendar) -> EKEvent? {
  guard let uid = g["u"] as? String else { return nil }
  guard let o = g["o"] as? String else {
    return store.calendarItems(withExternalIdentifier: uid).compactMap { $0 as? EKEvent }
      .first { $0.calendar?.calendarIdentifier == cal.calendarIdentifier }
  }
  let entier = o.count == 10
  guard let origine = entier ? moment(o, 0, .current) : ISO8601DateFormatter().date(from: o) else { return nil }
  // Un passage déplacé n'est plus à sa place d'origine : on cherche aussi autour du jour affiché.
  var autour = [origine]
  if let d = g["d"] as? String, let m = moment(d, 720, paris) { autour.append(m) }
  for centre in autour {
    let p = store.predicateForEvents(withStart: centre.addingTimeInterval(-2 * 86400),
                                     end: centre.addingTimeInterval(2 * 86400), calendars: [cal])
    let trouve = store.events(matching: p).first {
      guard ($0.calendarItemExternalIdentifier ?? "").hasPrefix(uid), let d = $0.occurrenceDate else { return false }
      return abs(d.timeIntervalSince(origine)) < (entier ? 43200 : 60)
    }
    if let trouve { return trouve }
  }
  return nil
}

func remplir(_ e: EKEvent, _ ev: Objet) -> Bool {
  guard let t = ev["t"] as? String, let d = ev["d"] as? String, let f = ev["f"] as? String else { return false }
  let entier = ev["j"] as? Bool ?? false
  let zone = entier ? TimeZone.current : paris
  guard let debut = moment(d, entier ? 0 : ev["s"] as? Int ?? 0, zone),
        let fin = moment(f, entier ? 0 : ev["e"] as? Int ?? 0, zone), fin >= debut else { return false }
  let etait = e.isAllDay
  e.title = t
  let l = ev["l"] as? String ?? ""
  if l != (e.location ?? "") { e.location = l.isEmpty ? nil : l }
  e.isAllDay = entier
  if !entier && (etait || e.timeZone == nil) { e.timeZone = paris }
  e.startDate = debut
  e.endDate = fin
  return true
}

func faire(_ g: Objet, _ cal: EKCalendar?) -> Objet {
  guard let cal else { return ["ok": false, "erreur": "Ce compte Google n'est pas dans le Calendrier du Mac"] }
  guard cal.allowsContentModifications else { return ["ok": false, "erreur": "Google ne laisse que lire cet agenda"] }
  let op = g["op"] as? String ?? ""
  let portee: EKSpan = g["q"] as? String == "suite" ? .futureEvents : .thisEvent
  do {
    if op == "ajout" {
      let e = EKEvent(eventStore: store)
      e.calendar = cal
      e.timeZone = paris
      guard remplir(e, g["ev"] as? Objet ?? [:]) else { return ["ok": false, "erreur": "Demande incomplète"] }
      try store.save(e, span: .thisEvent, commit: true)
      return ["ok": true, "u": e.calendarItemExternalIdentifier ?? ""]
    }
    guard let e = trouver(g, cal) else { return ["ok": false, "introuvable": true] }
    if op == "suppr" {
      try store.remove(e, span: portee, commit: true)
      return ["ok": true]
    }
    guard remplir(e, g["ev"] as? Objet ?? [:]) else { return ["ok": false, "erreur": "Demande incomplète"] }
    try store.save(e, span: portee, commit: true)
    return ["ok": true]
  } catch {
    return ["ok": false, "erreur": String(error.localizedDescription.prefix(160))]
  }
}

let args = CommandLine.arguments
guard args.count == 3 else { exit(2) }
func repondre(_ r: Objet) {
  if let d = try? JSONSerialization.data(withJSONObject: r) { try? d.write(to: URL(fileURLWithPath: args[2]), options: .atomic) }
}

if args[1] == "--autoriser" {
  let fini = DispatchSemaphore(value: 0)
  store.requestFullAccessToEvents { _, _ in fini.signal() }
  _ = fini.wait(timeout: .now() + 600)
  repondre(["acces": accord()])
  exit(0)
}

guard accord() == "complet" else { repondre(["acces": accord(), "agendas": [:], "gestes": [:]]); exit(0) }
guard let lu = try? Data(contentsOf: URL(fileURLWithPath: args[1])),
      let demande = (try? JSONSerialization.jsonObject(with: lu)) as? Objet else { exit(2) }
store.refreshSourcesIfNecessary()
var calendriers: [String: EKCalendar] = [:], peut: Objet = [:], rep: Objet = [:]
for a in demande["agendas"] as? [Objet] ?? [] {
  guard let id = a["id"] as? String, let c = calendrier(a) else { continue }
  calendriers[id] = c
  peut[id] = c.allowsContentModifications
}
for g in demande["gestes"] as? [Objet] ?? [] {
  if let id = g["id"] as? String { rep[id] = faire(g, calendriers[g["a"] as? String ?? ""]) }
}
repondre(["acces": "complet", "agendas": peut, "gestes": rep])
