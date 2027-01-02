<script>
  // Le thème d'une tâche pour un jour : une de ses idées, ou un sujet écrit ici. Un clic sur une idée la
  // choisit et referme ; les vidéos qui se tournent à la file se cochent à plusieurs. `fait(mise)` : son heure se
  // choisit au-dessus (aujourd'hui, sur une ligne, pour voir ses idées tout de suite) et un bouton valide les deux ;
  // `heure` : celle où il a déjà cliqué ; `quitte` : elle quitte Today pour ce jour-là, à lui de le changer. Même
  // fenêtre que ThemeSheet (lib/avenir.dart).
  import { onMount, untrack } from 'svelte';
  import Pastille from './Pastille.svelte';
  import Icone from './Icone.svelte';
  import Heures from './Heures.svelte';
  import { app, planThemes, leftToday, dueOn, repeats, ymd, hm } from './store.svelte.js';
  import { aPlacer, heureProposee, heuresPrises, poser } from './heures.js';
  import { journee, prevoirA } from './journee.js';
  import { faceCam, cleanIdea, sameIdea, ideaTitle, ideasCount, suggestions } from './idees.js';
  import { sousIdee, trameDite } from './trame.js';
  import { iconeIdee } from './genres.js';
  import Fiche from './Fiche.svelte';
  import { themeChoices, themesSet, themeDay, themesAreIdeas, themePlanned, ideaOf } from './themes.js';
  let { t, day, close, fait = null, heure = null, quitte = false } = $props();
  const long = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
  const short = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const cap = (x) => x[0].toUpperCase() + x.slice(1);
  const now = untrack(() => new Date(app.now));
  // Encore à faire aujourd'hui : elle peut quitter Today pour ce jour-là. D'office quand il la déplace, ou qu'elle ne
  // vient pas ce jour-là d'elle-même.
  const part = untrack(() => !!fait && ymd(day) !== ymd(now) && leftToday(t));
  let leaving = $state(untrack(() => part && (quitte || !dueOn(t, day))));
  // Le thème d'aujourd'hui part avec elle, à côté de ceux qu'elle avait déjà ce jour-là.
  const la = untrack(() => themesSet(t, day));
  const carried = untrack(() => (leaving ? themesSet(t, now).filter((x) => !la.includes(x)) : []));
  let choices = $state.raw(untrack(() => [...carried.map((x) => ideaOf(t, x)), ...themeChoices(t, day).filter((i) => !carried.includes(i.texte))]));
  const before = untrack(() => (themePlanned(t, day) ? la : []));
  let chosen = $state([...la, ...carried]);
  // Chaque idée compte : on en prévoit autant qu'on veut en faire.
  const several = untrack(() => faceCam(t) || (!!fait && (chosen.length > 1 || (ideasCount(t) && suggestions(t).length > 0))));
  const auj = untrack(() => ymd(day) === ymd(now));
  // À cocher à plusieurs avec l'heure au-dessus : une ligne par idée, comme pour les cocher faites (Idees.svelte).
  const serre = untrack(() => several && !!fait);
  let open = $state(''); // l'idée lue en entier
  // Son heure ce jour-là ; une ligne déjà placée la garde.
  const lines = untrack(() => (fait ? journee(day) : []));
  const own = untrack(() => lines.find((x) => x.tache === t) ?? aPlacer(t, day));
  let at = $state(untrack(() => (heure ?? (fait ? heureProposee(lines, journee(now), t, day, now) : 0))));
  let line = $state('');
  // Déjà tournée ; une idée devenue une vidéo de Publier, elle, peut encore se prévoir.
  const twin = $derived(themesAreIdeas(t) ? sameIdea(t, line) : null);
  const known = $derived(twin?.etat === 'faite' && !twin.video);
  const written = $derived(known ? '' : cleanIdea(line));
  const same = $derived(!written && chosen.length === before.length && chosen.every((x) => before.includes(x)));
  let dialog, field;
  onMount(() => { dialog.showModal(); if (!choices.length && !fait) field.focus(); });
  /** Son heure et son thème, d'un coup. */
  function validate() {
    const l = several || !written ? [...new Set([...chosen, ...(written ? [written] : [])])] : [written];
    const dire = fait; // lu avant de refermer : il dit de quelle tâche et de quel jour on parle
    const mise = prevoirA(t, day, at, l, leaving ? now : null);
    close();
    dire(mise);
  }
  const pick = (x) => (several ? flip(x) : fait ? (chosen = chosen.includes(x) ? [] : [x]) : save([x]));
  function save(l) {
    planThemes(t, day, l);
    close();
  }
  function another() {
    if (!written) return;
    const x = sameIdea(t, written)?.texte ?? written;
    if (!choices.some((i) => i.texte === x)) choices = [{ texte: x }, ...choices];
    if (!chosen.includes(x)) chosen.push(x);
    line = '';
  }
  const flip = (x) => (chosen = chosen.includes(x) ? chosen.filter((y) => y !== x) : [...chosen, x]);
</script>

<dialog bind:this={dialog} aria-label="Choisir le thème" oncancel={close}>
  <header>
    <Pastille {t} size={34} />
    <h2>{t.title}<small>{auj ? "Aujourd'hui" : cap(long.format(day))}</small></h2>
    <button class="x" aria-label="Fermer" onclick={close}>✕</button>
  </header>
  {#if fait}<div class="heure"><Heures bind:value={at} prises={heuresPrises(lines, own.cle)} plie={auj} /></div>{/if}
  <form onsubmit={(e) => { e.preventDefault(); several ? another() : written && !fait && save([written]); }}>
    <Icone k="lightbulb" c="#e9a217" />
    <input aria-label="Thème" bind:this={field} bind:value={line} placeholder={serre ? 'Idée nouvelle' : 'Thème'} autocapitalize="sentences" />
    {#if several && written}<button title="Ajouter un autre thème" aria-label="Ajouter un autre thème"><Icone k="add" /></button>{/if}
  </form>
  {#if known}<p class="known">{twin.realiseeLe ? 'Cette idée est déjà faite' : 'Cette idée est dans tes archives'}</p>{/if}
  <ul>
    {#each choices as i (i.texte)}
      {@const on = chosen.includes(i.texte)}
      {@const other = leaving && carried.includes(i.texte) ? null : themeDay(t, i.texte, day)}
      {@const whole = open === i.texte}
      <li>
        {#if serre}
          {@const k = iconeIdee(i, t)}
          <div class="ligne">
            <button class="idea square" class:on aria-pressed={on} onclick={() => pick(i.texte)}>
              <i class="mark" aria-hidden="true"></i>{#if k}<Pastille {k} size={22} />{/if}<span class:whole>{ideaTitle(i)}</span>
              {#if other}<em>{cap(short.format(other))}</em>{/if}
            </button>
            {#if i.texte.length > 58 || trameDite(i)}
              {@const dit = whole ? 'Replier' : 'Lire en entier'}
              <button class="more" title={dit} aria-label={dit} aria-expanded={whole} onclick={() => (open = whole ? '' : i.texte)}><Icone k={whole ? 'expand_less' : 'expand_more'} /></button>
            {/if}
          </div>
          {#if whole}<Fiche task={t} idea={i} />{/if}
        {:else}
        <button class="idea" class:on class:square={several} aria-pressed={on} onclick={() => pick(i.texte)}>
          <i class="mark" aria-hidden="true"></i>
          <span>{ideaTitle(i)}{#if sousIdee(i, t, { avecJour: false })}<small>{sousIdee(i, t, { avecJour: false })}</small>{/if}</span>
          {#if other}<em>{cap(short.format(other))}</em>{/if}
        </button>
        {/if}
      </li>
    {/each}
  </ul>
  {#if fait}
    <footer class="both">
      {#if part && repeats(t)}<label><span>Retirer d'aujourd'hui</span><input type="checkbox" role="switch" bind:checked={leaving} /></label>{/if}
      <button class="btn primary ok" disabled={known} onclick={validate}>Mettre à {hm(poser(lines, own, at).heure)}</button>
    </footer>
  {:else if several}
    <footer><button class="action" disabled={same} onclick={() => save([...chosen, ...(written ? [written] : [])])}>Enregistrer</button></footer>
  {:else if written}
    <footer><button class="action" onclick={() => save([written])}>Enregistrer</button></footer>
  {:else if before.length}
    <footer><button onclick={() => save([])}>Retirer le thème</button></footer>
  {/if}
</dialog>

<style>
  dialog { width: min(94vw, 520px); max-height: 85dvh; margin: auto; padding: 0 18px 16px; box-sizing: border-box; border: none;
           border-radius: 20px; background: var(--card); color: var(--ink); overflow: auto; overscroll-behavior: contain; }
  dialog::backdrop { background: #0007; }
  header { position: sticky; top: 0; z-index: 1; display: flex; align-items: center; gap: 11px; padding: 12px 0; background: var(--card); }
  h2 { flex: 1; min-width: 0; margin: 0; font-size: 18px; line-height: 1.2; }
  small { display: block; font-size: 12.5px; line-height: 1.35; font-weight: 500; color: var(--sub); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  h2 small { font-size: 13.5px; }
  button, input { font: inherit; color: inherit; background: var(--soft); border: 1px solid var(--line); border-radius: 12px; min-height: 40px; padding: 8px 12px; }
  button { cursor: pointer; font-size: 14px; font-weight: 700; }
  button:disabled { opacity: .5; cursor: default; }
  .x { border: none; background: none; }
  .heure { margin-bottom: 12px; }
  form { display: flex; align-items: center; gap: 8px; margin: 2px 0 8px; font-size: 19px; }
  input { flex: 1; min-width: 0; font-size: 16px; }
  .known { margin: 0 0 8px; font-size: 13px; color: var(--p0); }
  ul { list-style: none; margin: 0; padding: 0; }
  li + li { border-top: 1px solid var(--line); }
  .idea { width: 100%; display: flex; align-items: center; gap: 12px; padding: 9px 2px; border: none; border-radius: 0; background: none; text-align: left; font-weight: 600; }
  .idea:hover { background: color-mix(in srgb, var(--sub) 8%, transparent); }
  .idea span { flex: 1; min-width: 0; }
  .idea.on { font-weight: 800; }
  .idea em { font-style: normal; font-size: 12px; font-weight: 800; color: var(--sub); white-space: nowrap; }
  .ligne { display: flex; align-items: center; }
  .ligne .idea { flex: 1; min-width: 0; padding: 8px 2px; font-weight: 500; }
  .ligne .idea.on { font-weight: 600; }
  .ligne span:not(.whole) { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .more { flex: none; border: none; background: none; padding: 4px 6px; font-size: 20px; line-height: 1; color: var(--sub); }
  .mark { flex: none; width: 18px; height: 18px; border: 2px solid var(--sub); border-radius: 50%; box-sizing: border-box; }
  .square .mark { border-radius: 5px; }
  .on .mark { border-color: #8b5cf6; background: #8b5cf6; box-shadow: inset 0 0 0 3px var(--card); }
  /* Il couvre aussi la marge du bas : rien ne dépasse dessous quand la liste défile. */
  footer { position: sticky; bottom: -16px; margin-bottom: -16px; display: flex; justify-content: flex-end; padding: 10px 0 16px; background: var(--card); }
  .action { background: var(--ink); color: var(--card); }
  .both { flex-direction: column; gap: 10px; }
  .both label { display: flex; align-items: center; justify-content: space-between; font-weight: 700; cursor: pointer; }
  .both label input { flex: none; width: 20px; height: 20px; min-height: 0; margin: 0; padding: 0; accent-color: var(--accent); cursor: pointer; }
  .both .ok { padding: 11px; font-size: 15px; font-weight: 800; border-color: transparent; background: var(--accent); color: var(--on-accent); }
</style>
