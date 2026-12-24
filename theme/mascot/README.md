# Porgand mascot brief — DJänk, the DJ rabbit

Status: concept, 2026-12-17. Original character (not Bugs Bunny — Warner
Bros. IP, not public domain). Counterpart to CachyOS's DJ girl; Porgand's
default icon remains the KoollooK griffin — mascot is for community,
Welcome, splash, stickers, social.

## Concept

A rabbit DJ who eats carrots between drops. Long ears up through/around
headphones, one paw on a turntable, carrot in the other paw (or carrot as
the tonearm needle). Confident, unbothered, Estonian winter-night palette:
deep charcoal/teal background, elephant-bone gold (#e7bf7e) accents,
carrot orange as the single hot color.

## Name

**DJänk** — decided 2026-12-17. DJ + *jänku* (Estonian for bunny,
affectionate), spelled with the ä. The Porgand assistant avatar/name
also carries it. Earlier candidates: Porgu, Jänku, DJ Porgand, Kõrv,
Beatjänes.

## Design rules

- Original silhouette: ears + headphones readable at 32px; no grey/white
  Bugs-like coloring scheme (use cream/bone fur with teal/gold gear, or
  dark fur with bone belly) to stay clearly distinct.
- Sunglasses are canonical: DJänk wears black sunglasses everywhere
  (wallpapers, splash, avatar, stickers), headphones over/around them.
- Carrot always present (Porgand = carrot): eaten, held, or as equipment.
- Works as: sticker, avatar, Welcome illustration, splash cameo next to
  griffin, loading animation (ears bounce to beat), 404/empty states.
- Vector master required before official use (SVG), plus PNG exports.
  Concept art is AI-generated draft only; final art should be redrawn/
  commissioned so Porgand owns it cleanly.

## Poses to develop

1. Hero: behind decks, carrot in paw, ears up
2. Eating carrot, headphones around neck (idle/About)
3. Ears as equalizer bars (audio/STT contexts)
4. With griffin (Porgand + KoollooK lockup)
5. Sleeping on carrot (suspend/empty state)

## Avatar animations

`avatar/` holds the DJänk assistant avatar and its animation variants
(MIT, same as the griffin art): `djank.webp` (still), `idle-connecting.mp4`,
`making-something.mp4`, `milestone-level-up.mp4`, `working-waiting.mp4`,
`waking.mp4`. Sunglasses on, carrot in paw.

## Sunglasses / plain variants

Every DJänk piece ships in both versions (2026-12-18): canonical file
(sunglasses, except Griffin Storm whose canonical stays plain) plus
`-sunglasses` and `-plain` siblings — wallpapers
(`2560x1440-sunglasses.webp` / `2560x1440-plain.webp`), splash
(`griffin-splash-sunglasses.webp` / `griffin-splash-plain.webp`),
concept sheet and avatar still. Avatar animation variants are
sunglasses-only; the wink loop (`avatar/djank-wink.mp4` / `.gif`)
lifts the sunglasses, right-eye wink, left-corner smirk, drops them back.

## Background variants (DJänk alone)

All solo DJänk content in `avatar/` ships in white, black and
transparent versions: stills `-white.webp` / `-black.webp` /
`-transparent.png`, animations `-white.mp4` / `-black.mp4` /
`-transparent.webm` (VP9 alpha), wink GIF in all three too.
Cutouts are edge-connected white removal, so white fur/shirt stay solid.


## Where the animations are used

All six 5-second animations are wired into KoollooK (2026-12-24):
assistant greeting/busy/connecting/thought/success, Booth states,
editor/deploy/install progress, splash waking cameo and the mascot
helper `PlayAvatar` cameo. State map + inventory:
`docs/DJANK-ANIMATION.md`; manifest:
`shared/djank-animation/avatar-animations.json`. Binaries stay only
here; deploy copies transparent variants to the user bundle.
