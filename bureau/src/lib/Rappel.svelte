<script>
  // Fiche d'un rappel : une phrase, un jour, une heure. Comme lib/rappels.dart sur le téléphone.
  import Icone from './Icone.svelte';
  import { ymd, dateOf, saveReminder, toggleReminder, removeReminder } from './store.svelte.js';
  import { parseReminder, defaultTime, when } from './rappel.js';
  import { GENRES, isPhone, telUrl } from './types.js';
  import { focusNow } from './focus.js';
  import Rythme from './Rythme.svelte';
  import Genres from './Genres.svelte';

  let { event = null, day = null, close, done = () => {} } = $props();
  let text = $state(event?.label ?? '');
  let date = $state(event ? event.date : ymd(day ?? new Date()));
  const pad = (n) => String(n).padStart(2, '0');
  const clock = (m) => `${pad(Math.floor(m / 60))}:${pad(m % 60)}`;
  let time = $state(clock(event ? event.start : defaultTime(day ?? new Date())));
  let genre = $state(event?.genre ?? 'perso');
  let repeat = $state(event?.repeat ?? '');
  let days = $state([...(event?.days ?? [])]);
  let dom = $state(event?.dom ?? 0);
  let tel = $state(event?.tel ?? '');
  let repeating = $state(!!event?.repeat); // la répétition reste repliée tant qu'on n'en veut pas
  let datePicked = false, timePicked = false; // choisi à la main : la phrase ne le change plus
  let genrePicked = false;
  const g = $derived(GENRES[genre] ?? GENRES.perso);

  function typed() {
    const r = parseReminder(text);
    if (r.day && !datePicked) {
      date = ymd(r.day);
      if (r.minutes == null && !timePicked && !event) time = clock(defaultTime(r.day));
    }
    if (r.minutes != null && !timePicked) time = clock(r.minutes);
    // « Appeler Noémie » : c'est un appel, le champ du numéro arrive.
    if (!event && !genrePicked) genre = /^\s*(appeler|rappeler|appel)(?![a-zà-ÿ])/i.test(text) ? 'appel' : 'perso';
  }
  // « Une fois » choisi dans la répétition : elle se replie.
  $effect(() => {
    if (repeating && repeat === '') repeating = false;
  });
  function toggleRepeat() {
    repeating = !repeating;
    if (repeating && !repeat) {
      repeat = 'semaine';
      if (!days.length) days = [((dateOf(date).getDay() + 6) % 7) + 1];
    }
  }
  function save(e) {
    e?.preventDefault();
    const label = parseReminder(text).text;
    if (!label || !date || !time) return;
    const [h, m] = time.split(':').map(Number);
    saveReminder(event, label, dateOf(date), h * 60 + m, repeating ? repeat : '',
      { genre, days, dom, tel: genre === 'appel' ? tel : '' });
    done(`Rappel ${when(dateOf(date), h * 60 + m)} : ${label}`);
    close();
  }
</script>

<svelte:window onkeydown={(k) => k.key === 'Escape' && close()} />

<div class="veil" onclick={close} role="presentation"></div>
<form class="card" onsubmit={save}>
  <h3><Icone k={g.look} c={g.color} /> {genre !== 'perso' ? g.name : event ? 'Rappel' : 'Nouveau rappel'}</h3>
  <Genres bind:genre onpick={() => (genrePicked = true)} />
  <input class="text" use:focusNow bind:value={text} oninput={typed}
    placeholder={genre === 'appel' ? 'Appeler Noémie demain 15h' : 'Préparer la tablette dimanche 11h'} />
  {#if genre === 'appel'}
    <div class="tel">
      <input type="tel" bind:value={tel} placeholder="Numéro" aria-label="Numéro" />
      {#if isPhone(tel)}<a class="btn call" href={telUrl(tel)} title="Appeler"><Icone k="call" /> Appeler</a>{/if}
    </div>
  {/if}
  <div class="row">
    <input type="date" bind:value={date} onchange={() => (datePicked = true)} aria-label="Jour" />
    <input type="time" bind:value={time} onchange={() => (timePicked = true)} aria-label="Heure" />
    <button type="button" class="rep" class:on={repeating} onclick={toggleRepeat}
      title={repeating ? 'Ne plus répéter' : 'Répéter'} aria-label="Répéter" aria-pressed={repeating}><Icone k="repeat" /></button>
  </div>
  {#if repeating}<Rythme bind:repeat bind:days bind:dom from={dateOf(date)} />{/if}
  <div class="actions">
    {#if event}
      <button type="button" class="btn del" onclick={() => { removeReminder(event); close(); }}>Supprimer</button>
      <button type="button" class="btn" onclick={() => { toggleReminder(event); close(); }}>{event.done ? 'À refaire' : "C'est fait"}</button>
    {/if}
    <span class="grow"></span>
    <button type="button" class="btn" onclick={close}>Annuler</button>
    <button class="btn primary" disabled={!text.trim()}>Enregistrer</button>
  </div>
</form>

<style>
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .4); z-index: 30; }
  .card {
    position: fixed; z-index: 31; top: 16vh; left: 50%; transform: translateX(-50%); width: min(500px, 92vw);
    background: var(--card); border: 1px solid var(--line); border-radius: 18px; padding: 20px;
    display: flex; flex-direction: column; gap: 10px; box-shadow: 0 20px 60px rgba(0, 0, 0, .3);
  }
  h3 { margin: 0; font-size: 18px; }
  .text { font-size: 16px; }
  .row, .tel { display: flex; gap: 10px; }
  .row input, .tel input { flex: 1; min-width: 0; font-weight: 700; }
  .rep { width: 46px; flex: none; border: 1.5px solid var(--line); border-radius: 10px; font-size: 17px; opacity: .55; }
  .rep.on { opacity: 1; border-color: #0d9488; background: color-mix(in srgb, #0d9488 14%, transparent); }
  .call { text-decoration: none; white-space: nowrap; }
  .actions { display: flex; align-items: center; gap: 8px; padding-top: 6px; }
  .grow { flex: 1; }
  .del { color: var(--p0); }
  .btn:disabled { opacity: .45; cursor: default; }
</style>
