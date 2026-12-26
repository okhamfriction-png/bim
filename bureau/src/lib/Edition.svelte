<script>
  // La saisie d'un événement Google : un nouveau (au jour donné), ou celui qu'on modifie. Ce qu'il
  // change se voit tout de suite, et part dans Google par le Mac. Comme EventSheet sur le téléphone
  // (lib/evenement.dart).
  import Icone from './Icone.svelte';
  import { app, ymd, addDays } from './store.svelte.js';
  import { colorOf, createEvent, editEvent, google, writable } from './google.svelte.js';
  import { daysBetween, plusDays, whole } from './gestes.js';
  import { focusNow } from './focus.js';
  import { GENRES, EVENT_GENRE_ORDER, eventGenre, withGenre } from './types.js';
  import Genres from './Genres.svelte';

  let { event = null, day = null, close, said = () => {} } = $props();
  const was = event ? whole(event) : null;
  const clock = (m) => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
  const minutes = (c) => +c.slice(0, 2) * 60 + +c.slice(3, 5);

  // Un nouveau : l'heure ronde qui vient, pour une heure.
  const now = new Date(app.now);
  const late = now.getHours() === 23;
  const d0 = day ? ymd(day) : ymd(late ? addDays(now, 1) : now);
  const s0 = late ? (day ? 540 : 0) : (now.getHours() + 1) * 60;
  const start = was ?? { t: '', l: '', d: d0, s: s0, f: s0 === 1380 ? plusDays(d0, 1) : d0, e: (s0 + 60) % 1440 };

  // Son genre : l'émoji en tête de son nom (ou deviné) ; le champ ne montre que le nom.
  const g0 = eventGenre(start.t);
  let genre = $state(g0.genre);
  const kind = $derived(GENRES[genre]);
  let t = $state(was ? g0.name : '');
  let l = $state(start.l);
  let all = $state(!!start.j);
  let d = $state(start.d);
  let f = $state(start.f);
  let s = $state(clock(start.j ? 540 : start.s));
  let e = $state(clock(start.j ? 600 : start.e));
  let a = $state(event?.a ?? (writable().some((x) => x.id === google.last) ? google.last : writable()[0]?.id));
  let need = $state(false); // « Ajouter » pressé alors que rien n'est écrit
  let asking = $state(false); // dans une série, ou avec des invités : on demande avant
  let field = $state(null);

  const at = (j, c) => daysBetween(start.d, j) * 1440 + minutes(c);
  /** Déplacer le début déplace la fin d'autant ; une fin avant le début n'a pas de sens. */
  function setStart(nd, ns) {
    if (!nd || !ns) return;
    const end = at(f, e) + at(nd, ns) - at(d, s);
    d = nd;
    s = ns;
    f = plusDays(start.d, Math.floor(end / 1440));
    e = clock(((end % 1440) + 1440) % 1440);
  }
  function setEnd(nf, ne) {
    if (!nf || !ne) return;
    const before = all ? nf < d : at(nf, ne) < at(d, s);
    f = before ? d : nf;
    e = before ? s : ne;
  }
  function toggle() {
    all = !all;
    // À la journée, minuit du lendemain ne compte pas comme un jour de plus.
    if (all && e === '00:00' && f > d) f = plusDays(f, -1);
    if (!all && at(f, e) <= at(d, s)) {
      const end = at(d, s) + 60;
      f = plusDays(start.d, Math.floor(end / 1440));
      e = clock(end % 1440);
    }
  }
  const made = () => {
    const name = event ? t.trim() : t.trim()[0].toUpperCase() + t.trim().slice(1);
    return {
      // Le genre part dans Google avec le nom, en émoji. Un genre seulement deviné, qu'on n'a pas
      // changé, ne touche pas au nom.
      t: event && genre === g0.genre && !g0.mark ? name : withGenre(name, genre),
      l: l.trim().slice(0, 200), ...(all ? { j: true } : {}),
      d, s: all ? 0 : minutes(s), f, e: all ? 0 : minutes(e),
    };
  };
  function save(rest = null) {
    if (!t.trim()) {
      need = true;
      field?.focus();
      return;
    }
    const ev = made();
    if (!event) createEvent(a, ev);
    else {
      if (JSON.stringify(ev) === JSON.stringify(was)) return close();
      if (rest === null && (event.o || event.i === 1)) {
        asking = true;
        return;
      }
      editEvent($state.snapshot(event), ev, rest === true);
    }
    close();
    said("C'est noté. Google suit d'ici une minute.");
  }
</script>

<svelte:window onkeydown={(k) => k.key === 'Escape' && close()} />
<div class="veil" onclick={close} role="presentation"></div>
<form class="card" onsubmit={(x) => { x.preventDefault(); save(); }}>
  <h3>{#if kind}<Icone k={kind.look} c={kind.color} />{:else}<i style="background: {colorOf(a)}"></i>{/if}{kind?.name ?? (event ? 'Modifier' : 'Nouvel événement')}</h3>
  <Genres bind:genre order={EVENT_GENRE_ORDER} clearable />
  <input class="text" class:need bind:this={field} use:focusNow bind:value={t} oninput={() => (need = false)} aria-label="Son nom"
    placeholder={need ? "Écris d'abord son nom ici" : 'Son nom'} />
  <div class="when">
    <span>Début</span>
    <input type="date" value={d} onchange={(x) => setStart(x.currentTarget.value, s)} aria-label="Jour du début" />
    {#if !all}<input type="time" value={s} onchange={(x) => setStart(d, x.currentTarget.value)} aria-label="Heure du début" />{/if}
  </div>
  <div class="when">
    <span>Fin</span>
    <input type="date" value={f} min={d} onchange={(x) => setEnd(x.currentTarget.value, e)} aria-label="Jour de la fin" />
    {#if !all}<input type="time" value={e} onchange={(x) => setEnd(f, x.currentTarget.value)} aria-label="Heure de la fin" />{/if}
  </div>
  <label><input type="checkbox" checked={all} onchange={toggle} /> Toute la journée</label>
  <!-- Un appel : le numéro ; sinon l'adresse, qui s'ouvrira dans Google Maps. -->
  {#if genre === 'appel'}
    <span class="champ"><Icone k="call" /><input type="tel" bind:value={l} placeholder="Numéro" aria-label="Numéro" /></span>
  {:else}
    <span class="champ"><Icone k="place" /><input bind:value={l} placeholder="Adresse" aria-label="Adresse" /></span>
  {/if}
  <!-- Dans quel agenda : on ne change pas d'agenda un événement qui existe déjà. -->
  {#if !event && writable().length > 1}
    <div class="which">
      {#each writable() as x (x.id)}
        <button type="button" class:on={a === x.id} onclick={() => (a = x.id)} aria-pressed={a === x.id}>
          <i style="background: {colorOf(x.id)}"></i>{x.nom}</button>
      {/each}
    </div>
  {/if}
  {#if asking}
    <p>{event.o ? 'Modifier lesquels ?' : ''} {event.i === 1 ? 'Les invités seront prévenus.' : ''}</p>
  {/if}
  <div class="actions">
    <button type="button" class="btn" onclick={close}>Annuler</button>
    {#if asking && event.o}
      <button type="button" class="btn primary" onclick={() => save(false)}>Celui-ci seulement</button>
      <button type="button" class="btn primary" onclick={() => save(true)}>Celui-ci et les suivants</button>
    {:else if asking}
      <button type="button" class="btn primary" onclick={() => save(false)}>Modifier</button>
    {:else}
      <button class="btn primary">{event ? 'Enregistrer' : 'Ajouter'}</button>
    {/if}
  </div>
</form>

<style>
  .champ { display: flex; align-items: center; gap: 9px; color: var(--sub); }
  .champ input { flex: 1; min-width: 0; }
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .4); z-index: 30; }
  .card {
    position: fixed; z-index: 31; top: 14vh; left: 50%; transform: translateX(-50%); width: min(460px, 92vw);
    background: var(--card); border: 1px solid var(--line); border-radius: 18px; padding: 20px;
    display: flex; flex-direction: column; gap: 11px; box-shadow: 0 20px 60px rgba(0, 0, 0, .3);
  }
  h3 { margin: 0; font-size: 18px; display: flex; align-items: center; gap: 10px; }
  i { width: 13px; height: 13px; border-radius: 4px; flex: none; }
  .text { font-size: 16px; }
  .text.need { border-color: #ef4444; box-shadow: 0 0 0 3px color-mix(in srgb, #ef4444 18%, transparent); }
  .text.need::placeholder { color: #ef4444; }
  .when { display: flex; align-items: center; gap: 8px; }
  .when span { width: 52px; font-weight: 800; color: var(--sub); }
  .when input { flex: 1; min-width: 0; font-weight: 700; }
  label { display: flex; align-items: center; gap: 8px; font-weight: 700; cursor: pointer; }
  label input { width: auto; }
  .which { display: flex; flex-wrap: wrap; gap: 8px; }
  .which button { display: flex; align-items: center; gap: 8px; padding: 7px 12px; border-radius: 99px; font-weight: 700;
                  border: 1.5px solid var(--line); color: var(--sub); }
  .which button.on { border-color: var(--accent); color: var(--ink); background: color-mix(in srgb, var(--accent) 14%, transparent); }
  p { margin: 0; font-weight: 700; }
  .actions { display: flex; flex-wrap: wrap; justify-content: flex-end; gap: 8px; padding-top: 4px; }
</style>
