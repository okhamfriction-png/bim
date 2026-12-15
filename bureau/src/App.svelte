<script>
  import {
    app, sync, ymd, dateOf, addDays, weekStart, valueWeek, valueToday,
    healthTotal, HEALTH, bonus, BONUS_EVERY, saveUi, valueBetween, targetOf,
  } from './lib/store.svelte.js';
  import Kpi from './lib/Kpi.svelte';
  import Sante from './lib/Sante.svelte';
  import Panier from './lib/Panier.svelte';
  import Dictee from './lib/Dictee.svelte';
  import Jour from './lib/Jour.svelte';
  import Agenda from './lib/Agenda.svelte';
  import Settings from './lib/Settings.svelte';
  import Notes from './lib/Notes.svelte';
  import Liaison from './lib/Liaison.svelte';
  import { findLiaison } from './lib/liaison.js';

  // Ouvert depuis un lien de liaison (…#relier=bim1.…) : on demande le code court, et on
  // retire aussitôt le code de l'adresse.
  const given = findLiaison(location.hash);
  if (given) window.history.replaceState(null, '', location.pathname + location.search);
  let liaison = $state(given ? { mode: 'receive', code: given } : null); // { mode: send | receive, code? }
  // Pas relié : c'est le bandeau en haut de page qui le dit et qui propose de relier.
  let settings = $state(false);
  let notice = $state('');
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
  let dictating = $state(false);
  let toast = $state('');
  function said(msg) {
    toast = msg;
    setTimeout(() => (toast = ''), 3500);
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
  // Tout en haut : où en est la semaine. Les points gagnés depuis lundi face à la cible.
  const target = $derived(targetOf(ymd(weekStart())));
  const weekPts = $derived(valueWeek());
  const todayPts = $derived(valueToday());
  const dow = $derived((now.getDay() + 6) % 7);
  const fmtDate = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const fmtShort = new Intl.DateTimeFormat('fr-FR', { day: 'numeric', month: 'short' });
  const semaine = $derived(`${fmtShort.format(mon)} – ${fmtShort.format(addDays(mon, 6))}`);
  // Les points de la semaine passée, pour situer celle-ci.
  const before = $derived(valueBetween(addDays(mon, -7).getTime(), mon.getTime()));
  // Onglets : un bloc seul, ou « Tout » pour ceux cochés dans les réglages.
  const TABS = [['jour', 'Tout'], ['agenda', 'Agenda'], ['notes', 'Notes'], ['kpi', 'KPI']];
  const show = (k) => (app.ui.focus ? app.ui.focus === k : app.ui.blocks[k]);
  const cols = $derived(TABS.filter(([k]) => show(k)).length);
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
    <nav class="tabs" aria-label="Blocs affichés">
      <button class:on={!app.ui.focus} onclick={() => focus('')} title="Les blocs cochés dans les réglages">Mes blocs</button>
      {#each TABS as [k, name]}
        <button class:on={app.ui.focus === k} onclick={() => focus(k)}>{name}</button>
      {/each}
    </nav>
    <span class="grow"></span>
    <button class="sync {app.sync}" onclick={sync} title={app.sync === 'error' ? app.error : 'Synchroniser'}>
      <i></i>{app.sync === 'ok' ? 'Synchronisé' : app.sync === 'sync' ? 'Synchro…' : app.sync === 'error' ? 'Erreur de synchro' : 'Non relié'}
    </button>
    <a class="btn" href="../?mobile=1" title="L'appli complète, au format téléphone">Version mobile</a>
    <button class="btn" onclick={() => (dictating = true)} title="Dicter une note, une tâche, des courses">🎤 Dicter</button>
    <button class="btn" onclick={() => (settings = true)}>Réglages</button>
  </header>

  <!-- Pas relié : rien de ce qui est rangé ailleurs ne peut s'afficher. On le dit en haut, en
       clair, plutôt que de montrer une appli qui a l'air vide. -->
  {#if !(app.repo && app.token)}
    <div class="unlinked" role="alert">
      <span class="uicon">🔌</span>
      <div class="utext">
        <b>Ce navigateur n'est pas relié à tes données</b>
        <span>Tes tâches, ton agenda et tes notes sont rangés ailleurs : ils n'apparaîtront ici qu'une
          fois ce navigateur relié. Sur ton téléphone : Réglages → Relier un autre appareil.</span>
      </div>
      <button class="btn primary" onclick={() => openLiaison('receive')}>Relier avec un code de liaison</button>
      <button class="btn" onclick={() => (settings = true)}>À la main</button>
    </div>
  {/if}

  <!-- Tout en haut : où en est la semaine. La barre est posée sur les sept jours — si elle
       dépasse le jour en cours, la semaine est en avance. -->
  <div class="points" title="Points gagnés depuis lundi, face à la cible de la semaine">
    <div class="pnum">
      <span class="star">★</span><b>{weekPts}</b><span class="of">{target > 0 ? `/ ${target} pts` : 'pts'}</span>
      <small>cette semaine</small>
    </div>
    <div class="pbar">
      <div class="ptrack"><i style="width: {target > 0 ? Math.min(100, (weekPts / target) * 100) : 0}%"></i></div>
      <div class="pdays">{#each ['L', 'M', 'M', 'J', 'V', 'S', 'D'] as l, i}<span class:now={i === dow}>{l}</span>{/each}</div>
    </div>
    <div class="pside">
      <b class:up={todayPts > 0}>+{todayPts} aujourd'hui</b>
      <span class="bonus" class:has={tokens.left > 0} title="Un jeton tous les {BONUS_EVERY} points d'abordage de rue ; il se dépense dans l'appli du téléphone">
        🎟️ {tokens.left > 0 ? `${tokens.left} jeton${tokens.left > 1 ? 's' : ''} bonus à dépenser` : `Jeton bonus : ${tokens.progress} / ${BONUS_EVERY} pts de rue`}
      </span>
    </div>
  </div>

  <main style="grid-template-columns: repeat({cols}, minmax(0, 1fr))">
    {#if show('jour')}
      <section class="block">
        <Jour />
      </section>
    {/if}

    {#if show('agenda')}
      <section class="block">
        <div class="head"><div><h2>Agenda</h2><span class="muted">Blocs fixes, dates et rappels</span></div></div>
        <Agenda {said} />
      </section>
    {/if}

    {#if show('kpi')}
      <section class="block">
        <div class="head"><div><h2>Tableau de bord</h2><span class="muted">La semaine choisie et les chiffres</span></div></div>
        <div class="scroll">
          <div class="head accent">
            <div>
              <h2>Semaine du {semaine}</h2>
              <span class="muted">Elle se boucle dimanche à minuit, toute seule</span>
            </div>
          </div>
          <div class="score" title="Points gagnés du lundi au dimanche">
            <span class="ball">🏀</span>
            <div class="num">{#key value}<b>{value}</b>{/key}<span>pts {kpiBack === 0 ? 'cette semaine' : 'cette semaine-là'}</span></div>
            <div class="track">
              <small>{kpiBack === 0 ? `+${valueToday()} aujourd'hui · ` : ''}{before === 0 ? 'première semaine comptée' : value === before ? "comme la semaine d'avant" : `${value > before ? '+' : ''}${value - before} vs la semaine d'avant`}</small>
            </div>
            <span class="chip">🌱 Santé {sante}/{7 * HEALTH.length}</span>
          </div>
          <div>
            <Sante sprint={ymd(mon)} />
          </div>
          <Kpi />
        </div>
      </section>
    {/if}

    {#if show('notes')}
      <section class="block">
        <div class="head"><div><h2>Notes</h2><span class="muted">Courses et coffre chiffré, partagés avec le téléphone</span></div></div>
        <Notes liaison={() => openLiaison('receive')} />
      </section>
    {/if}
  </main>
</div>

{#if settings}<Settings close={() => (settings = false)} liaison={openLiaison} />{/if}
{#if liaison}{#key liaison}<Liaison mode={liaison.mode} code={liaison.code} close={() => (liaison = null)} done={linked} />{/key}{/if}
{#if notice}<div class="notice" role="status">{notice}</div>{/if}
{#if dictating}<Dictee close={() => (dictating = false)} done={said} />{/if}
{#if toast}<div class="toast">{toast}</div>{/if}
<Panier />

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
  .date { font-weight: 800; font-size: 16px; text-transform: capitalize; }
  .points { display: flex; align-items: center; gap: 18px; flex-wrap: wrap; margin: 0 20px 14px;
            padding: 11px 16px; border-radius: 16px; background: var(--card); border: 1px solid var(--line); }
  .pnum { display: flex; align-items: baseline; gap: 7px; white-space: nowrap; }
  .pnum .star { color: var(--ok); font-size: 20px; }
  .pnum b { font-size: 32px; line-height: 1; font-weight: 900; color: var(--ok); }
  .pnum .of { font-size: 16px; font-weight: 800; }
  .pnum small { font-size: 12.5px; font-weight: 700; color: var(--sub); }
  .pbar { flex: 1; min-width: 220px; display: flex; flex-direction: column; gap: 4px; }
  .ptrack { height: 9px; border-radius: 99px; background: var(--line); overflow: hidden; }
  .ptrack i { display: block; height: 100%; background: var(--ok); border-radius: 99px; transition: width .3s; }
  .pdays { display: grid; grid-template-columns: repeat(7, 1fr); text-align: center;
           font-size: 11px; font-weight: 700; color: var(--sub); }
  .pdays .now { color: var(--ink); font-weight: 900; }
  .pside { display: flex; flex-direction: column; gap: 2px; align-items: flex-end; font-size: 13.5px; }
  .pside b { font-weight: 800; color: var(--sub); }
  .pside b.up { color: var(--ok); }
  .bonus { color: var(--sub); font-size: 12.5px; }
  .bonus.has { color: #d97706; font-weight: 800; }
  .bar { height: 6px; border-radius: 99px; background: var(--line); overflow: hidden; }
  .bar i { display: block; height: 100%; background: var(--ok); border-radius: 99px; transition: width .3s; }
  .grow { flex: 1; }
  .toast {
    position: fixed; bottom: 24px; left: 50%; transform: translateX(-50%); z-index: 40; max-width: 80vw;
    background: var(--ink); color: var(--bg); padding: 10px 16px; border-radius: 12px; font-weight: 700;
  }
  .tabs { display: flex; gap: 2px; padding: 3px; background: var(--line); border-radius: 11px; }
  .tabs button { padding: 6px 13px; border-radius: 8px; font-size: 13.5px; font-weight: 800; color: var(--sub); }
  .tabs button.on { background: var(--card); color: var(--ink); }
  .closed { font-size: 13.5px; }
  a.btn { text-decoration: none; color: inherit; }
  .sync { display: flex; align-items: center; gap: 7px; font-size: 13px; font-weight: 700; color: var(--sub); }
  .sync i { width: 9px; height: 9px; border-radius: 50%; background: var(--p4); }
  .sync.ok i { background: var(--ok); }
  .sync.sync i { background: var(--accent); }
  .sync.error i { background: var(--p0); }
  .sync.error { color: var(--p0); }
  .unlinked { display: flex; align-items: center; gap: 14px; flex-wrap: wrap; margin: 0 20px 14px;
              padding: 14px 16px; border-radius: 16px; border: 1.5px solid #f59e0b;
              background: color-mix(in srgb, #f59e0b 12%, var(--card)); }
  .uicon { font-size: 26px; }
  .utext { flex: 1; min-width: 260px; display: flex; flex-direction: column; gap: 3px; }
  .utext b { font-size: 16.5px; font-weight: 800; }
  .utext span { font-size: 14px; line-height: 1.4; color: var(--ink); }
  main { flex: 1; min-height: 0; display: grid; gap: 16px; padding: 0 20px 20px; }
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
  .score .chip { color: var(--ink); font-weight: 800; font-size: 13.5px; white-space: nowrap; padding: 5px 10px; border-radius: 99px; border: 1px solid var(--line); }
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
    position: fixed; left: 50%; bottom: 24px; transform: translateX(-50%); z-index: 30;
    background: var(--ink); color: var(--card); padding: 12px 18px; border-radius: 12px;
    font-weight: 700; box-shadow: var(--shadow);
  }
  @media (max-width: 900px) {
    main { grid-template-columns: 1fr !important; overflow: auto; }
    .block { min-height: 70vh; }
  }
</style>
