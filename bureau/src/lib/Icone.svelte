<script>
  // Une icône : un sujet (story, face, youtube…) ou un bouton (edit, history…). Le même tracé qu'au
  // téléphone et dans le widget, tiré de lib/icones.dart par bin/icones.py. Elle suit la taille et la
  // couleur du texte autour d'elle.
  import { LOOKS, GLYPHS } from './icones.js';
  let { k, c = null } = $props();
</script>

<svg viewBox="0 0 24 24" aria-hidden="true" style:color={c}><path d={LOOKS[k]?.d ?? GLYPHS[k]} /></svg>

<style>
  svg { display: inline-block; flex: none; width: 1.25em; height: 1.25em; fill: currentColor; vertical-align: -.28em; }
</style>
