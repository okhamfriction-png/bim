<script>
  // Le « + » d'un bloc, au bout de son en-tête : un rond de la couleur du bloc. Ce qu'on ajoute ici va
  // ici. Comme sur le téléphone (AddPlus, lib/ajout.dart).
  import Icone from './Icone.svelte';
  let { tip, color, ink = '#fff', onclick } = $props(); // ink : le « + » lui-même, sombre sur le jaune
</script>

<button style="--c: {color}; --i: {ink}" {onclick} title={tip} aria-label={tip}><Icone k="add" c="var(--i)" /></button>

<style>
  button { flex: none; width: 30px; height: 30px; margin: 3px 4px 3px 6px; padding: 0; display: grid; place-items: center;
           border: none; border-radius: 50%; background: var(--c); font-size: 21px; line-height: 1; cursor: pointer;
           transition: transform .18s cubic-bezier(.34, 1.56, .64, 1); }
  button:hover { transform: scale(1.1); }
  @media (prefers-reduced-motion: reduce) { button { transition: none; } }
</style>
