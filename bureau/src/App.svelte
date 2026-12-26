<script>
  import Icone from './lib/Icone.svelte';
  import { connected, offWhy,
    app, sync, ymd, dateOf, addDays, weekStart, valueWeek, valueToday,
    healthTotal, HEALTH, HEALTH_MAX, bonus, BONUS_EVERY, saveUi, valueBetween, kidsWeek, startDay,
  } from './lib/store.svelte.js';
  import { weekHistory } from './lib/kpi.js';
  import Kpi from './lib/Kpi.svelte';
  import Sante from './lib/Sante.svelte';
  import Panier from './lib/Panier.svelte';
  import RangFete from './lib/RangFete.svelte';
  import Jour from './lib/Jour.svelte';
  import Ajout from './lib/Ajout.svelte';
  import { appear } from './lib/motion.js';
  import { typeColor } from './lib/types.js';
  import { writable, colorOf } from './lib/google.svelte.js';
  import Recap from './lib/Recap.svelte';
  import Agenda from './lib/Agenda.svelte';
  import Settings from './lib/Settings.svelte';
  import Reseau from './lib/Reseau.svelte';
  import Notes from './lib/Notes.svelte';
  import Liaison from './lib/Liaison.svelte';
  import { findLiaison } from './lib/liaison.js';

  startDay(); // la veille est rangée, les vidéos du jour repartent à blanc

  // Ouvert depuis un lien de liaison (…#relier=bim1.…) : on demande le code court, et on
  // retire aussitôt le code de l'adresse.
  const given = findLiaison(location.hash);
  if (given) window.history.replaceState(null, '', location.pathname + location.search);
  let liaison = $state(given ? { mode: 'receive', code: given } : null); // { mode: send | receive, code? }
  // Pas relié : c'est le bandeau en haut de page qui le dit et qui propose de relier.
  let settings = $state(false);
  let notice = $state('');
  let adding = $state(false); // le choix du « + » est ouvert
  let plus = $state(null);
  // Le « + » prend les couleurs de ce qu'il ajoute : tâche, rappel, événement.
  const plusBg = $derived(`linear-gradient(135deg, var(--accent), ${typeColor('rappel')}${writable().length ? `, ${colorOf(writable()[0].id)}` : ''})`);
  let recap = $state(null); // le récap ouvert : { first? }, la tâche dont la fiche s'ouvre d'emblée
  // Lien collé dans un onglet Bim déjà ouvert : seul le fragment change, la page ne se recharge pas.
  window.addEventListener('hashchange', () => {
    const c = findLiaison(location.hash);
    if (!c) return;
    window.history.replaceState(null, '', location.pathname + location.search);
    settings = false;
    liaison = { mode: 'receive', code: c };
  });
  function openLiaison(mode) {
    settings = false;
    liaison = { mode };
  }
  function linked(vaultFound) {
    notice = vaultFound
      ? 'Relié. Ton coffre de notes s\'ouvre avec ton code habituel, dans Notes.'
      : 'Relié.';
    setTimeout(() => (notice = ''), 7000);
  }
  // Le mot qui passe en bas. `undo` : de quoi revenir sur ce qui vient d'être fait (une tâche
  // cochée quitte la liste, « Annuler » la remet).
  let toast = $state(null);
  let toastTimer;
  function said(msg, undo = null) {
    clearTimeout(toastTimer);
    toast = { msg, undo };
    toastTimer = setTimeout(() => (toast = null), undo ? 6000 : 3500);
  }
  function unsay() {
    const undo = toast?.undo;
    clearTimeout(toastTimer);
    toast = null;
    undo?.();
  }

  $effect(() => {
    let t = app.ui.theme;
    if (t === 'auto') {
      // Mode horaire : sombre entre les deux heures choisies.
      const h = new Date(app.now).getHours();
      const { darkFrom: d, lightFrom: l } = app.ui;
      const dark = d === l ? false : d > l ? h >= d || h < l : h >= d && h < l;
      t = dark ? 'dark' : 'light';
    }
    document.documentElement.dataset.theme = t === 'system' ? '' : t;
  });
  sync();

  const now = $derived(new Date(app.now));
  // Le haut du tableau de bord suit la période choisie juste en dessous.
  const kpiBack = $derived({ now: 0, last: 1, 4: 0, 12: 0 }[app.ui.kpiPeriod ?? 'now'] ?? 0);
  const mon = $derived(addDays(weekStart(), -7 * kpiBack));
  const value = $derived(
    kpiBack === 0 ? valueWeek() : valueBetween(mon.getTime(), addDays(mon, 7).getTime()));
  const sante = $derived(healthTotal(ymd(mon)));
  const tokens = $derived(bonus());
  // Tout en haut : où en est la semaine, en un chiffre.
  const weekPts = $derived(valueWeek());
  const todayPts = $derived(valueToday());
  const fmtDate = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const fmtShort = new Intl.DateTimeFormat('fr-FR', { day: 'numeric', month: 'short' });
  const semaine = $derived(`${fmtShort.format(mon)} – ${fmtShort.format(addDays(mon, 6))}`);
  // Avec ou sans enfants : une semaine ne se compare qu'à la dernière de la même sorte.
  const kids = $derived(kidsWeek(mon));
  const sort = $derived(kids ? 'avec enfants' : 'sans enfants');
  const before = $derived(
    weekHistory(addDays(mon, -7), 8).filter((w) => w.kids === kids && w.counted).at(-1)?.pts ?? null);
  // Une vue à la fois, choisie par les quatre icônes du bas.
  const TABS = [['jour', 'Ordre du jour'], ['agenda', 'Agenda'], ['notes', 'Notes'], ['kpi', 'KPI']];
  const view = $derived(TABS.some(([k]) => k === app.ui.focus) ? app.ui.focus : 'jour');
  const show = (k) => view === k;
  function focus(k) {
    app.ui.focus = k;
    saveUi();
  }
  // Le logo rafraîchit tout : il envoie et récupère les données, puis recharge la page.
  let refreshing = $state(false);
  async function refresh() {
    refreshing = true;
    try {
      await sync();
    } catch {}
    location.reload();
  }
</script>

<div class="app">
  <header>
    <button class="logo" class:spin={refreshing} onclick={refresh} disabled={refreshing}
      title="Synchroniser puis recharger toute la page" aria-label="Rafraîchir Bim">bim <i>↻</i></button>
    <span class="date">{fmtDate.format(now)}</span>
    <button class="pts" onclick={() => focus('kpi')}
      title="Points de la semaine · +{todayPts} aujourd'hui · {tokens.left > 0 ? `${tokens.left} jeton${tokens.left > 1 ? 's' : ''} bonus à dépenser` : `jeton bonus : ${tokens.progress} / ${BONUS_EVERY} pts de rue`}">
      <!-- Le nombre, puis le ballon : « 3 ballons ». Pas de mot, le ballon dit ce qu'on compte. -->
      <b>{weekPts}</b>
      <span class="ball"><Icone k="sports_basketball" c="#f97316" /></span>
    </button>
    <span class="grow"></span>
    <!-- Vert, tout va bien : un clic resynchronise. Rouge : il ouvre de quoi relier. -->
    <button class="sync" onclick={() => (connected() ? sync() : (settings = true))} title={connected() ? 'Connecté' : offWhy()}><Reseau /></button>
    {#if view === 'jour'}
      <button class="ico" onclick={() => (recap = {})} title="Récap des tâches à venir" aria-label="Récap des tâches à venir">
        <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4" width="18" height="17" rx="2.5" /><path d="M16 2v4M8 2v4M7.5 11h9M7.5 15.5h5.5" /></svg>
      </button>
    {/if}
    <a class="ico" href="../?mobile=1" title="L'appli complète, au format téléphone" aria-label="Version mobile">
      <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="6.5" y="2.5" width="11" height="19" rx="2.5" /><path d="M11 18h2" /></svg>
    </a>
    <button class="ico" onclick={() => (settings = true)} title="Réglages" aria-label="Réglages">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z" /><circle cx="12" cy="12" r="3" /></svg>
    </button>
  </header>

  <!-- Pas relié : rien de ce qui est rangé ailleurs ne peut s'afficher. On le dit en haut, en
       clair, plutôt que de montrer une appli qui a l'air vide. -->
  {#if !(app.repo && app.token)}
    <div class="unlinked" role="alert">
      <span class="uicon"><Icone k="link_off" /></span>
      <div class="utext">
        <b>Ce navigateur n'est pas relié à tes données</b>
        <span>Tes tâches, ton agenda et tes notes sont rangés ailleurs : ils n'apparaîtront ici qu'une
          fois ce navigateur relié. Sur ton téléphone : Réglages → Relier un autre appareil.</span>
      </div>
      <button class="btn primary" onclick={() => openLiaison('receive')}>Relier avec un code de liaison</button>
      <button class="btn" onclick={() => (settings = true)}>À la main</button>
    </div>
  {/if}

  <main>
    {#if show('jour')}
      <section class="block" in:appear>
        <Jour {said} />
      </section>
    {/if}

    {#if show('agenda')}
      <section class="block" in:appear>
        <div class="head"><div><h2>Agenda</h2><span class="muted">Blocs fixes, dates et rappels</span></div></div>
        <Agenda {said} />
      </section>
    {/if}

    {#if show('kpi')}
      <section class="block" in:appear>
        <div class="head"><div><h2>Tableau de bord</h2><span class="muted">La semaine choisie et les chiffres</span></div></div>
        <div class="scroll">
          <div class="head accent">
            <div>
              <h2>Semaine du {semaine}</h2>
              <span class="muted">Elle se boucle dimanche à minuit, toute seule</span>
            </div>
          </div>
          <div class="score" title="Points gagnés du lundi au dimanche">
            <span class="ball"><Icone k="sports_basketball" c="#f97316" /></span>
            <div class="num">{#key value}<b>{value}</b>{/key}<span>pts {kpiBack === 0 ? 'cette semaine' : 'cette semaine-là'}</span></div>
            <div class="track">
              <small>{kpiBack === 0 ? `+${valueToday()} aujourd'hui · ` : ''}{before == null ? `${kpiBack === 0 ? 'première' : 'Première'} semaine ${sort}` : value > before ? `+${value - before} vs la dernière ${sort}` : `${kpiBack === 0 ? 'dernière' : 'Dernière'} ${sort} : ${before} pts`}</small>
            </div>
            <span class="chip" class:kids><Icone k={kids ? 'family_restroom' : 'self_improvement'} /> {kids ? 'Avec enfants' : 'Sans enfants'}</span>
            <span class="chip"><Icone k="spa" c="#22c55e" /> Santé {sante}/{7 * HEALTH_MAX * HEALTH.length}</span>
          </div>
          <div>
            <Sante sprint={ymd(mon)} />
          </div>
          <Kpi />
        </div>
      </section>
    {/if}

    {#if show('notes')}
      <section class="block" in:appear>
        <div class="head"><div><h2>Notes</h2><span class="muted">Courses et coffre chiffré, partagés avec le téléphone</span></div></div>
        <Notes liaison={() => openLiaison('receive')} />
      </section>
    {/if}
  </main>
</div>

<!-- Les quatre vues, puis le « + » : des icônes seules, qui survolent l'écran, comme sur le
     téléphone. Ni barre ni libellé : le nom de chacune est dans son infobulle. -->
<nav class="dock" aria-label="Vue affichée">
  <button class:on={view === 'jour'} onclick={() => focus('jour')} aria-label="Ordre du jour"
    title="Ordre du jour : l'agenda du jour, Today, To do, la santé">
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 6.5l1.8 1.8L8 5M3 12.5l1.8 1.8L8 11M3 18.5l1.8 1.8L8 17M12 6.5h9M12 12.5h9M12 18.5h9" /></svg>
  </button>
  <button class:on={view === 'agenda'} onclick={() => focus('agenda')} aria-label="Agenda" title="Agenda">
    <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4" width="18" height="18" rx="2.5" /><path d="M16 2v4M8 2v4M3 10h18" /></svg>
  </button>
  <button class:on={view === 'notes'} onclick={() => focus('notes')} aria-label="Notes" title="Notes">
    <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="4" y="3" width="16" height="18" rx="2.5" /><path d="M8 8h8M8 12h8M8 16h5" /></svg>
  </button>
  <button class:on={view === 'kpi'} onclick={() => focus('kpi')} aria-label="KPI" title="KPI : la semaine et les chiffres">
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M22 7l-8.5 8.5-5-5L2 17" /><path d="M16 7h6v6" /></svg>
  </button>
  <button class="add" class:open={adding} bind:this={plus} style="background: {plusBg}" onclick={() => (adding = !adding)}
    aria-label={adding ? 'Fermer' : 'Ajouter'} aria-expanded={adding} title={adding ? 'Fermer' : 'Ajouter une tâche, un rappel, un événement'}>
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14" /></svg>
  </button>
</nav>

<Ajout {said} edit={(t) => (recap = { first: t })} anchor={plus} bind:menu={adding} />
{#if recap}{#key recap}<Recap first={recap.first} close={() => (recap = null)} />{/key}{/if}
{#if settings}<Settings close={() => (settings = false)} liaison={openLiaison} />{/if}
{#if liaison}{#key liaison}<Liaison mode={liaison.mode} code={liaison.code} close={() => (liaison = null)} done={linked} />{/key}{/if}
{#if notice}<div class="notice" role="status">{notice}</div>{/if}
{#if toast}
  <div class="toast" role="status">
    <span>{toast.msg}</span>
    {#if toast.undo}<button onclick={unsay}>Annuler</button>{/if}
  </div>
{/if}
<Panier />
<RangFete />

<style>
  .app { height: 100%; display: flex; flex-direction: column; }
  /* La semaine et les chiffres, posés dans le tableau de bord : chacun garde sa largeur. */
  .scroll > div { min-width: 0; overflow-x: auto; }
  header { display: flex; align-items: center; gap: 16px; padding: 12px 20px; }
  .logo {
    background: var(--accent); color: var(--on-accent); font-weight: 900; font-size: 18px;
    padding: 3px 11px; border-radius: 9px; letter-spacing: -.5px; display: inline-flex; align-items: center; gap: 6px;
  }
  .logo i { font-style: normal; font-size: 15px; display: inline-block; }
  .logo:hover i { transform: rotate(60deg); transition: transform .2s; }
  .logo.spin i { animation: turn .7s linear infinite; }
  @keyframes turn { to { transform: rotate(360deg); } }
  .date { display: inline-block; font-weight: 800; font-size: 16px; }
  .date::first-letter { text-transform: uppercase; }
  /* Les points de la semaine : un chiffre vert, un ballon. */
  .pts { display: inline-flex; align-items: center; gap: 6px; padding: 5px 10px 5px 13px; border-radius: 99px;
         background: color-mix(in srgb, var(--ok) 13%, var(--card)); font-size: 14px; font-weight: 800;
         color: var(--ink); white-space: nowrap; }
  .pts .ball { font-size: 17px; line-height: 1; }
  .pts b { font-size: 18px; font-weight: 900; color: var(--ok); line-height: 1; }
  /* Les boutons à icône seule : version mobile, réglages. */
  .ico { width: 38px; height: 38px; display: grid; place-items: center; border-radius: 11px;
         border: 1px solid var(--line); background: var(--card); color: var(--ink); flex: none; }
  .ico:hover { border-color: var(--sub); }
  .ico svg, .dock svg { width: 21px; height: 21px; fill: none; stroke: currentColor; stroke-width: 2;
                        stroke-linecap: round; stroke-linejoin: round; }
  /* Les quatre vues : pas de barre, chaque icône seule sur son rond, posée sur l'écran.
     Le conteneur laisse passer les clics : seuls les ronds en prennent. */
  .dock { position: fixed; left: 50%; bottom: 18px; transform: translateX(-50%); z-index: 5;
          display: flex; gap: 16px; pointer-events: none; }
  .dock button { pointer-events: auto; width: 52px; height: 52px; border-radius: 50%; display: grid; place-items: center;
                 color: var(--ink); background: color-mix(in srgb, var(--card) 92%, transparent);
                 backdrop-filter: blur(12px); -webkit-backdrop-filter: blur(12px);
                 box-shadow: 0 6px 20px rgba(0, 0, 0, .28);
                 transition: transform .18s cubic-bezier(.34, 1.56, .64, 1), background-color .26s ease-out, color .26s ease-out; }
  .dock button:hover { transform: translateY(-2px); }
  .dock button.on { background: var(--accent); color: var(--on-accent); transform: scale(1.06); }
  .dock svg { width: 24px; height: 24px; }
  /* Le « + » : en couleur, il tourne en « × » quand le choix est ouvert. */
  .dock .add { color: #fff; }
  .dock .add svg { width: 28px; height: 28px; stroke-width: 2.6; transition: transform .32s cubic-bezier(.34, 1.56, .64, 1); }
  .dock .add.open svg { transform: rotate(45deg); }
  @media (prefers-reduced-motion: reduce) { .dock button, .dock .add svg { transition: none; } }
  .grow { flex: 1; }
  .toast {
    position: fixed; bottom: 96px; left: 50%; transform: translateX(-50%); z-index: 40; max-width: 80vw;
    background: var(--ink); color: var(--bg); padding: 10px 16px; border-radius: 12px; font-weight: 700;
    display: flex; align-items: center; gap: 14px;
  }
  .toast span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .toast button { border: none; background: none; font: inherit; font-weight: 900; color: var(--accent); cursor: pointer; padding: 0; flex: none; }
  .closed { font-size: 13.5px; }
  .sync { display: grid; place-items: center; padding: 6px; border-radius: 10px; }
  .unlinked { display: flex; align-items: center; gap: 14px; flex-wrap: wrap; margin: 0 20px 14px;
              padding: 14px 16px; border-radius: 16px; border: 1.5px solid #f59e0b;
              background: color-mix(in srgb, #f59e0b 12%, var(--card)); }
  .uicon { font-size: 26px; }
  .utext { flex: 1; min-width: 260px; display: flex; flex-direction: column; gap: 3px; }
  .utext b { font-size: 16.5px; font-weight: 800; }
  .utext span { font-size: 14px; line-height: 1.4; color: var(--ink); }
  /* La vue descend jusqu'en bas de la fenêtre : les icônes flottent par-dessus, sans bande
     réservée. C'est chaque liste qui garde, tout à sa fin, la place de passer au-dessus d'elles. */
  main { flex: 1; min-height: 0; display: grid; grid-template-columns: minmax(0, 1fr); gap: 16px; padding: 0 20px 14px; }
  .block {
    background: var(--card); border: 1px solid var(--line); border-radius: 16px; overflow: hidden;
    display: flex; flex-direction: column; min-height: 0; box-shadow: var(--shadow);
  }
  .head { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 11px 14px; background: var(--soft); }
  .head.accent { background: color-mix(in srgb, var(--accent) 14%, var(--card)); }
  h2 { margin: 0; font-size: 16px; }
  .plan { font-size: 12.5px; font-weight: 700; color: var(--sub); text-align: right; }
  .plan.warn { color: var(--p0); }
  .tard {
    display: flex; align-items: center; justify-content: space-between; gap: 12px;
    padding: 9px 14px; font-size: 13.5px; font-weight: 700;
    background: color-mix(in srgb, var(--p1) 14%, var(--card));
    border-bottom: 1px solid var(--line);
  }
  .avance { color: var(--ok); }
  .retard { color: var(--p0); }
  .score { display: flex; align-items: center; gap: 14px; padding: 12px 16px; border-bottom: 1px solid var(--line); }
  .score .ball { font-size: 34px; line-height: 1; }
  .score .num { display: flex; align-items: baseline; gap: 7px; white-space: nowrap; }
  .score .num b { font-size: 40px; font-weight: 900; line-height: 1; color: var(--ok); display: inline-block; animation: bump .5s ease; }
  .score .num span { font-size: 16px; font-weight: 700; color: var(--sub); }
  .score .track { flex: 1; min-width: 80px; display: flex; flex-direction: column; gap: 5px; }
  .score .track .bar { height: 10px; border-radius: 99px; background: var(--line); overflow: hidden; }
  .score .track .bar i { display: block; height: 100%; border-radius: 99px; background: var(--ok); transition: width .6s ease; }
  .score small { color: var(--sub); font-size: 12.5px; }
  .score .chip.kids { border-color: #f59e0b; }
  .score .chip { display: inline-flex; align-items: center; gap: 6px; color: var(--ink); font-weight: 800; font-size: 13.5px; white-space: nowrap; padding: 5px 10px; border-radius: 99px; border: 1px solid var(--line); }
  @keyframes bump { 0% { transform: scale(1.5); } 100% { transform: scale(1); } }
  .scroll { overflow: auto; flex: 1; min-height: 0; }
  .sub {
    display: flex; justify-content: space-between; align-items: center; gap: 10px;
    padding: 9px 14px; border-top: 1px solid var(--line); background: var(--soft);
  }
  .fold {
    width: 100%; text-align: left; padding: 9px 14px; border-top: 1px solid var(--line);
    font-weight: 700; font-size: 13px; color: var(--sub); background: var(--soft);
  }
  .notice {
    position: fixed; left: 50%; bottom: 96px; transform: translateX(-50%); z-index: 30;
    background: var(--ink); color: var(--card); padding: 12px 18px; border-radius: 12px;
    font-weight: 700; box-shadow: var(--shadow);
  }
  @media (max-width: 900px) {
    main { overflow: auto; }
    .block { min-height: 360px; }
  }
  /* Écran étroit : l'en-tête tient en deux lignes nettes — le logo et les icônes, puis la date
     face aux points. Le point de synchro reste seul, sans son libellé. */
  @media (max-width: 760px) {
    header { gap: 9px; padding: 10px 12px; flex-wrap: wrap; }
    .logo { order: 1; }
    .grow { order: 2; }
    .sync { order: 3; }
    .ico { order: 4; }
    .date { order: 5; flex: 1 1 calc(100% - 130px); font-size: 15px; }
    .pts { order: 6; }
    .unlinked { margin: 0 12px 12px; }
    main { padding: 0 12px 10px; }
    .score { flex-wrap: wrap; }
  }
</style>
