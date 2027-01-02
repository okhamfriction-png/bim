<script>
  // Mettre une ligne un autre jour : le calendrier, puis son heure, et son thème pour une tâche qui se refait. Cette
  // fois-ci seulement : son créneau habituel et ses autres jours ne bougent pas. `vers` : le jour est déjà choisi.
  // Même chemin que deplacerLigne (lib/prevoir.dart).
  import { untrack } from 'svelte';
  import Prevoir from './Prevoir.svelte';
  import Theme from './Theme.svelte';
  import Heure from './Heure.svelte';
  import { app, ymd, dateOf, putOn } from './store.svelte.js';
  import { aPlacer, ditMise, heureLe } from './heures.js';
  import { poserLe } from './journee.js';
  import { seRefait } from './themes.js';
  let { x, vers = null, said = null, close } = $props();
  // La ligne change de boîte et s'en va, parfois avec ce composant : tout est lu en ouvrant.
  const l = untrack(() => x), t = l.tache, dire = untrack(() => said);
  const short = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  const cap = (s) => s[0].toUpperCase() + s.slice(1);
  let jour = $state(untrack(() => vers));
  function choose(d) {
    if (d) return (jour = d);
    const la = dateOf(t.pickedOn), heure = heureLe(t, la);
    putOn(t, null);
    close();
    dire?.(`To do : ${t.title}`, () => poserLe(t, la, heure));
  }
  /** Dit où elle est partie, avec de quoi revenir en arrière. */
  const fait = (mise) => dire?.(ditMise(mise, l.nom, { quand: ymd(jour) === ymd(new Date(app.now)) ? '' : `${cap(short.format(jour))}, ` }), mise.undo);
</script>

{#if !jour}<Prevoir x={l} {choose} {close} />
{:else if t && seRefait(t)}<Theme {t} day={jour} quitte {fait} {close} />
{:else}<Heure x={t ? aPlacer(t, jour) : l} {jour} pose {fait} {close} />{/if}
