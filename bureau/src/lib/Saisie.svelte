<script>
  // La saisie rapide d'une tâche : ce qu'il y a à faire et son type. Ouverte par un « + », elle sait déjà
  // où ça va (`into`) : 'today', 'todo' avec sa priorité, et depuis le récap une éphémère ('e') qui
  // choisit ses jours, une persistante ('p') sa boîte. Ouverte par le plus de
  // l'historique (`doneOn`, un jour aaaa-mm-jj), elle note une tâche faite ce jour-là, avec son compte. Dans Today,
  // elle montre d'abord ce qui existe (la face cam et ses idées, la story…) ; écrire cherche dedans, ou crée une tâche
  // nouvelle. `reprendre(ligne)` : il en a choisi une.
  // Comme sur le téléphone (AddTaskSheet, lib/ajout.dart).
  import Pastille from './Pastille.svelte';
  import Icone from './Icone.svelte';
  import { app, ymd, dateOf, addDays, addTask, addDone, PRIO, hm } from './store.svelte.js';
  import LigneExistante from './LigneExistante.svelte';
  import { TYPE_ORDER, TYPES, typeColor, sansAccents } from './types.js';
  import { focusNow } from './focus.js';
  import Heures from './Heures.svelte';
  import { aPlacer, ditMise, heureLibre, heuresPrises, remplacants } from './heures.js';
  import { journee, mettre } from './journee.js';
  import { seRefait } from './themes.js';

  let { into = '', doneOn = null, heure = null, close, rappel = null, reprendre = null, said = () => {}, edit = () => {} } = $props(); // heure : l'heure libre où il a cliqué
  let text = $state('');
  let type = $state('video');
  let box = $state(into === 'today' ? 'today' : 'todo');
  const placed = into === 'today' || into === 'todo'; // sa boîte est déjà dite
  let prio = $state(0); // dans To do : P0, que le filtre montre d'office, sauf s'il en choisit une autre
  let days = $state([new Date(app.now).getDay() || 7]); // les jours où une éphémère revient
  let need = $state(false); // « Ajouter » pressé alors que rien n'est écrit
  let field = $state(null);
  let n = $state(1); // ce qu'elle a compté, pour une tâche faite un jour passé
  const past = !!doneOn;
  // Dans la journée, elle a son heure : celle où il a cliqué, sinon la prochaine de libre.
  const la = journee(new Date(app.now));
  let at = $state(heure ?? heureLibre(la, new Date(app.now), new Date(app.now)));

  // Ce qui existe déjà et peut entrer dans la journée, comme pour ⇄, réduit à ce qu'il écrit : chaque mot doit s'y trouver.
  const existe = reprendre && into === 'today' ? remplacants(la, null, new Date(app.now), app.doc.tasks, app.doc.schedule) : [];
  const dans = new Set(la.map((y) => y.cle));
  const mots = $derived(sansAccents(text.trim()).split(/\s+/));
  const trouvees = $derived(existe.filter((y) => mots.every((m) => sansAccents(y.nom).includes(m))));
  const groupes = $derived([['', trouvees.filter((y) => !y.tache || seRefait(y.tache))], ['To do', trouvees.filter((y) => y.tache && !seRefait(y.tache))]]);
  const neuve = $derived(!existe.length || !!text.trim()); // il en écrit une nouvelle

  // Ce qu'on compte en notant après coup ce qui a été fait : les approches d'une sortie dans la rue,
  // les maximes, les vidéos. Sinon, ce que le type compte d'office.
  const PAST_UNITS = { drague: 'approches', micro: 'approches', maxime: 'maximes', video: 'vidéos' };
  const unit = $derived(past ? PAST_UNITS[type] ?? TYPES[type].unit : TYPES[type].unit);
  const ask = $derived(unit ? `Combien ${/^[aeiouyhâàéèêëîïôûü]/i.test(unit) ? "d'" : 'de '}${unit} ?` : '');
  // « hier », « le 14 déc. » : le jour où c'est noté fait.
  const pastDay = $derived.by(() => {
    if (!past) return '';
    const now = new Date(app.now);
    if (doneOn === ymd(addDays(now, -1))) return 'hier';
    if (doneOn === ymd(now)) return "aujourd'hui";
    return 'le ' + dateOf(doneOn).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short' });
  });

  const LETTERS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const NAMES = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
  // La catégorie d'une tâche posée d'ici, d'après son type.
  const HOMES = { video: 'Contenu', micro: 'Contenu', maxime: 'Contenu', theatre: 'Destiny', drague: 'Personnel', menage: 'Personnel', admin: 'Mission', appel: 'Mission', rappel: 'Personnel' };

  /** Il reste toujours un jour : sans aucun, elle ne reviendrait jamais. */
  function flip(d) {
    const l = days.includes(d) ? days.filter((x) => x !== d) : [...days, d];
    if (l.length) days = l.sort();
  }
  /** Crée la tâche ; `all` : et ouvre aussitôt sa fiche, pour tout régler. */
  function add(all) {
    const s = text.trim();
    if (!s) {
      need = true;
      field?.focus();
      return;
    }
    const title = s[0].toUpperCase() + s.slice(1);
    const back = into === 'e';
    const today = box === 'today' && !back && !past;
    const day = ymd(new Date(app.now));
    const opts = {
      // Mise dans Today et pas faite, elle retourne dans To do le lendemain : en P0, sous les yeux.
      priority: back || past ? 2 : today ? 0 : prio,
      domain: HOMES[type] ?? 'Personnel',
      pickedOn: today ? day : null,
      // Un appel du jour passe devant tout ; un appel à passer un jour attend dans To do.
      call: type === 'appel' && today,
      meta: {
        type,
        ...(unit ? { compte: unit } : {}),
        ...(today ? { heures: { [day]: at } } : {}),
        ...(back ? { repete: 'jours', depuis: day, jours: [...days] } : {}),
      },
    };
    // Depuis l'historique, la ligne apparaît sous les yeux : rien à annoncer.
    if (past) {
      addDone(title, opts, doneOn, n);
      return close();
    }
    const t = addTask(title, opts);
    // Ce qui était à cette heure-là passe après elle.
    const mise = today ? mettre(aPlacer(t, new Date(app.now)), new Date(app.now), at) : null;
    close();
    if (all) edit(t);
    else said(mise ? ditMise(mise, title) : `${today ? hm(at) : `To do · ${PRIO[prio]}`} : ${title}`);
  }
</script>

<svelte:window onkeydown={(e) => e.key === 'Escape' && close()} />
<div class="veil" onclick={close} role="presentation"></div>
<form class="card" onsubmit={(e) => { e.preventDefault(); add(false); }}>
  <h3><Icone k={past ? 'event_available' : 'add_task'} /> {past ? `Fait ${pastDay}`
    : `${into === 'e' ? 'Nouvelle éphémère' : into === 'p' ? 'Nouvelle persistante' : into === 'today' ? 'Ajouter à Today' : into === 'todo' ? 'Nouvelle tâche · To do' : 'Nouvelle tâche'}`}
    <!-- Rien à faire, juste à ne pas oublier : un rappel, à la même place dans la journée. -->
    {#if rappel && into === 'today'}<button type="button" class="cloche" onclick={rappel} title="Plutôt un rappel" aria-label="Plutôt un rappel"><Icone k="notifications_active" /></button>{/if}</h3>
  <input class="text" class:need bind:this={field} use:focusNow bind:value={text} oninput={() => (need = false)}
    placeholder={need ? "Écris d'abord ta tâche ici" : existe.length ? 'Chercher, ou nouvelle tâche' : 'Écris ta tâche ici'} />
  {#if trouvees.length}
    <div class="existe">
      {#each groupes as [nom, liste] (nom)}
        {#if nom && liste.length}<h4>{nom}</h4>{/if}
        {#each liste as y (y.cle)}<LigneExistante {y} heure={dans.has(y.cle) ? y.debut : null} onclick={() => reprendre(y)} />{/each}
      {/each}
    </div>
  {/if}
  {#if neuve}
  {#if into === 'e'}
    <div class="days" style="--c: {typeColor(type)}">
      {#each LETTERS as l, i}
        <button type="button" class:on={days.includes(i + 1)} onclick={() => flip(i + 1)} aria-pressed={days.includes(i + 1)}
          aria-label={NAMES[i]} title={NAMES[i]}>{l}</button>
      {/each}
    </div>
  {:else if !past}
    {#if !placed}
      <div class="seg">
        <button type="button" class:on={box === 'today'} onclick={() => (box = 'today')}>Today</button>
        <button type="button" class:on={box === 'todo'} onclick={() => (box = 'todo')}>To do</button>
      </div>
    {/if}
    {#if box === 'today'}<Heures bind:value={at} prises={heuresPrises(la)} plie />{/if}
    {#if box === 'todo'}
      <div class="prios">
        {#each PRIO as name, i}
          <button type="button" class:on={prio === i} style="--c: var(--p{i})" aria-pressed={prio === i} onclick={() => (prio = i)}>{name}</button>
        {/each}
      </div>
    {/if}
  {/if}
  <div class="types">
    {#each TYPE_ORDER as k}
      <button type="button" class="pick" class:on={type === k} style="--c: {typeColor(k)}" onclick={() => (type = k)}>
        <Pastille {k} size={34} /><small>{TYPES[k].short}</small>
      </button>
    {/each}
  </div>
  {#if past && unit}
    <div class="count" style="--c: {typeColor(type)}">
      <span>{ask}</span>
      <button type="button" disabled={n <= 1} onclick={() => (n = Math.max(1, n - 1))} aria-label="Un de moins" title="Un de moins">−</button>
      <b>{n}</b>
      <button type="button" onclick={() => n++} aria-label="Un de plus" title="Un de plus">+</button>
    </div>
  {/if}
  <div class="actions">
    <!-- Une tâche faite un jour passé se règle ensuite depuis sa ligne. -->
    {#if !past}
      <button type="button" class="btn" onclick={() => add(true)} title="L'ajouter et ouvrir sa fiche"><Icone k="tune" /> Tous les réglages</button>
    {/if}
    <span class="grow"></span>
    <button type="button" class="btn" onclick={close}>Annuler</button>
    <button class="btn primary">Ajouter</button>
  </div>
  {/if}
</form>

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .4); z-index: 30; }
  .card {
    position: fixed; z-index: 31; top: 10vh; max-height: 84vh; box-sizing: border-box; left: 50%; transform: translateX(-50%); width: min(500px, 92vw);
    background: var(--card); border: 1px solid var(--line); border-radius: 18px; padding: 20px;
    display: flex; flex-direction: column; gap: 12px; box-shadow: 0 20px 60px rgba(0, 0, 0, .3);
  }
  h3 { margin: 0; font-size: 18px; display: flex; align-items: center; gap: 8px; }
  .cloche { margin-left: auto; width: 34px; height: 34px; border-radius: 50%; font-size: 17px; line-height: 1; color: #0d9488; background: color-mix(in srgb, #0d9488 14%, transparent); }
  .text { font-size: 16px; }
  .existe { flex: 0 1 auto; min-height: 96px; margin: 0 -12px; padding: 0 20px; overflow-y: auto; overscroll-behavior: contain; }
  .existe h4 { margin: 12px 0 2px; font-size: 13px; font-weight: 900; color: var(--sub); }
  .text.need { border-color: #ef4444; box-shadow: 0 0 0 3px color-mix(in srgb, #ef4444 18%, transparent); }
  .text.need::placeholder { color: #ef4444; }
  .seg { display: flex; background: var(--soft); border: 1px solid var(--line); border-radius: 10px; padding: 2px; }
  .seg button { flex: 1; padding: 7px; border-radius: 8px; font-weight: 800; color: var(--sub); }
  .seg button.on { background: var(--card); color: var(--ink); box-shadow: var(--shadow); }
  .days { display: flex; gap: 6px; }
  .days button { flex: 1; height: 36px; border-radius: 10px; border: 1.5px solid var(--line); font-weight: 900; font-size: 13.5px; color: var(--sub); }
  .days button.on { border-color: var(--c); color: var(--ink); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .prios { display: flex; justify-content: center; gap: 8px; }
  .prios button { padding: 5px 14px; border-radius: 99px; border: 1.5px solid var(--line); font-size: 13px; font-weight: 700; color: var(--sub); }
  .prios button.on { border-color: var(--c); color: var(--ink); background: color-mix(in srgb, var(--c) 18%, transparent); }
  .types { display: flex; gap: 4px; }
  .pick { flex: 1; min-width: 0; display: flex; flex-direction: column; align-items: center; gap: 3px; opacity: .45; color: var(--sub); }
  .pick.on { opacity: 1; color: var(--c); }
  .pick small { font-size: 10.5px; font-weight: 800; white-space: nowrap; }
  .actions { display: flex; align-items: center; gap: 8px; padding-top: 4px; }
  .count { display: flex; align-items: center; gap: 8px; }
  .count span { flex: 1; font-weight: 700; color: var(--sub); }
  .count button { width: 36px; height: 36px; border-radius: 50%; border: 2px solid var(--c); color: var(--c);
                  font-size: 20px; font-weight: 900; line-height: 1; }
  .count button:disabled { border-color: var(--line); color: var(--line); cursor: default; }
  .count b { min-width: 44px; text-align: center; font-size: 26px; font-weight: 900; color: var(--c); }
  .grow { flex: 1; }
</style>
