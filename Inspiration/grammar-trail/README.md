# Grammar trail: final style mockups

These are the approved design boards for the Grammar hiking trail. Look here first when building the trail in SwiftUI.
Each board comes as:
- an `.svg` source, self-contained, which switches to dark mode with the system;
- a `-light.png` and a `-dark.png`, rendered at 2x.

## The idea

Grammar is a Duolingo-style trail through Korea. Kkul, the honey drop, hikes from checkpoint to checkpoint:

| Region | Theme |
|---|---|
| Seoul | spring |
| Bukhansan | autumn |
| Jeonju | summer |
| Gyeongju | winter |
| Busan | early summer, midday |
| Jeju | late autumn, golden hour |

Each lesson is one checkpoint. Each region ends with a stamp for Kkul's adventure book. Later:
- region outfits and accessories;
- the stamp book.

## Boards

| File | What it settles |
|---|---|
| `01-seoul-landscape` | The art style:<br>- flat poster layers<br>- banded sky<br>- a sun cut by sky stripes<br>- pill clouds<br>- landmarks as simple shapes<br>- a night version with honey-lit windows |
| `02-honey-checkpoints` | Duolingo-style checkpoint "cylinders" seen slightly from above, on the Seoul trail |
| `02-honey-checkpoints-states` | The checkpoint states, each with its own look:<br>- Done (check)<br>- Current (star, progress ring)<br>- Locked (hexagon, sand)<br>- Pressed<br>- Region stamp |
| `03-kkul-perspective-moods` | Kkul tilted to the same top-down view. Moods keep the tilt: sleepy, awake, happy, proud. |
| `04-kkul-trail-version` | **The trail Kkul**:<br>- no honey puddle<br>- Jigglypuff-style stubby feet, no legs, set wide apart<br>The puddle version stays everywhere else in the app (icon, empty states). |
| `05-seoul-trail` | Final Seoul trail. Kkul stands **on top of** the current checkpoint, and it is **pressed down** under his weight. |
| `05-seoul-trail-button-colors` | Options for the checkpoint under Kkul. **Warm brown** is the one in use; grey and slate were the alternatives. |
| `06-bukhansan-trail` | Final Bukhansan trail:<br>- dawn sky<br>- Insubong, Baegundae with the Taegukgi, Mangyeongdae<br>- the Bukhansanseong stone wall with an arched gate and pavilion<br>- autumn maples, granite boulders, twisted red pines |
| `07-jeonju-trail` | Final Jeonju trail:<br>- plum summer twilight, a big rising moon, a string of paper lanterns<br>- Jeondong Cathedral (brick, three slate domes) in front of the moon<br>- Pungnammun (stone base, one arch, two-tier roof) and Omokdae on its hill<br>- the Hanok Village laid out as a real village: three rows of walled houses on both sides of a stone lane that leads to the cathedral door, curbs and lantern posts along the lane<br>- crape myrtles, onggi jars, lantern posts and Gyeonggijeon's red Hongsalmun gate along the trail |
| `08-gyeongju-trail` | Final Gyeongju trail:<br>- winter morning: periwinkle, lilac and peach sky, a low pale sun cut by sky stripes, falling snow<br>- Cheomseongdae (two-step base, bottle-shaped body of stone courses, square window, 井 frame) in front of the sun<br>- Bulguksa on the snowy Tohamsan slope: stone terrace, the two-flight stair bridge with its arch, Jahamun gate, Beomyeongnu corner pavilion, corridor<br>- Daereungwon tumuli with snow caps on both sides of the observatory<br>- Donggung pavilions on their stone embankment above the frozen Wolji pond<br>- along the trail: Seokgatap, Dabotap, a stone lantern, a bare persimmon tree with fruit and a magpie, snowy pines |
| `09-busan-trail` | Final Busan trail:<br>- early-summer midday: clear blue sky, puffy clouds, a high sun cut by stripes, gulls<br>- Gwangan Bridge across the bay, with the LCT and Marine City towers of Haeundae behind its east end<br>- across the water, layered back to front: Gamcheon Culture Village on the mountain under a forest band, Yongdusan with Busan Tower, low downtown blocks, a harbor quay with boats<br>- Gamcheon built like the real village: stacked two- to four-floor houses with side faces, windows, flat and gabled roofs, blue rooftop water tanks, shaded alleys<br>- a red lighthouse on a breakwater with a pile of tetrapods<br>- on the beach: striped parasols with towels, starfish, shells, a seagull, a sandcastle |
| `10-jeju-trail` | Final Jeju trail:<br>- late-autumn golden hour seen from the Udo shore: apricot and cream sky, the low sun cut by stripes, setting behind Hallasan in the west<br>- Hallasan as a very broad, gentle shield with a low rocky crown, first snow and small side cones, never a pointy cone<br>- Seongsan Ilchulbong across the channel: sheer sea cliff with vertical joints, a broad crater rim with bare rock under it, a long grassy slope with the switchback path<br>- Seongsan-ri on the coastal plain that joins the mainland: a dense town of small flat-roofed houses with colored roofs, a breakwater harbor with a red light and boats, a sand cove, a black rocky shore with surf<br>- a haenyeo surfacing beside her orange float and net<br>- on the fields: black basalt walls with gaps, a walled tangerine orchard (trunks, branches, single leaves, fruit among them), a choga with a rope-net thatched roof and a jeongnang gate, a pair of dol hareubang, a grazing Jeju horse, silver grass |
| `05-seoul-trail-wide` | Seoul widened to 1760 to fill the screen (the board unchanged in the middle):<br>- west, Yeouido: the National Assembly's dome, the gold 63 Building, Parc.1's two towers with red frames, IFC; Mapo Bridge; a cherry-blossom road on the riverside path with forsythia below<br>- east, Jamsil: Lotte World's castle, the World Peace Gate's winged roof (never a torii: no crossbeam), Jamsil Bridge, Achasan and Namhansan; swan boats; Seokchon Lake ringed with cherry trees, a rental bike, a picnic mat and pop-up tent, benches<br>- forsythia as arching yellow sprays, not balls |
| `06-bukhansan-trail-wide` | Bukhansan widened to 1760, seen from the west, so north is left and south is right:<br>- north: Obongsan's five peaks with balanced boulders, Seoninbong's sheer dome, Jaunbong and Manjangbong's spires; the wall runs down to Bukmun in a saddle, a plain stone arch with no pavilion<br>- south: Nojeokbong, Bohyeonbong, Munsubong's rocky crest, Bibong with King Jinheung's stele, Seoul's haze below; the wall runs to Daenammun with its small pavilion<br>- ground: a granite rock pool under a little falls, dolttap, ginkgo, a chipmunk on a boulder, Jingwansa's iljumun and stone pagoda, a signpost, a jeongja under a red pine |
| `07-jeonju-trail-wide` | Jeonju widened to 1760, looking north over the Hanok Village, so west is left and east is right; the hanok rows and the lantern string run the whole width:<br>- west: Jeonju Gaeksa's Jupungwan hall between its lower wings, past Pungnammun<br>- east: Omokdae's hill runs on to the painted houses of Jaman Mural Village and Hanbyeokdang on its bluff<br>- ground: the Nambu Market night stalls (scene only), Jeonjucheon with the Namcheongyo bridge and its long Cheongyeonru pavilion (scene only), oiled-paper parasols, a pyeongsang with bibimbap, crape myrtles, onggi, lane lamps |
| `08-gyeongju-trail-wide` | Gyeongju widened to 1760:<br>- west: Tohamsan's range runs on to snowy Namsan; the covered Woljeonggyo bridge on stone piers, with a two-story gate pavilion at each end, over the frozen Namcheon<br>- east: two more Donggung pavilions on the embankment, Wolji's ice with a little pine island, Bunhwangsa's squat stone-brick pagoda with its corner lions, Myeonghwalsan behind<br>- ground: burial mounds, King Muyeol's turtle stele with its dragon capstone, stone warriors, persimmon trees with magpies, snowy pines, stone lanterns |
| `09-busan-trail-wide` | Busan widened to 1760; the sea and beach run the whole width:<br>- west: a second hill of Gamcheon's terraced houses (the board's village, mirrored) with the old downtown and fishing boats below, then Busan port with red and white container cranes, stacked containers and a container ship at the quay<br>- east: Haeundae's last towers; Gwangan Bridge comes ashore at Dalmaji hill, where the Blueline Park sky capsules run along the coast above a row of houses; the breakwater ends in tetrapods; Haedong Yonggungsa's halls and stone pagoda on the rocks above the sea<br>- ground: lifeguard chairs, beach parasols with towels, swim rings, sandcastles, seagulls, starfish, shells |
| `10-jeju-trail-wide` | Jeju widened to 1760, still looking west from the Udo shore:<br>- south (left): the sea past Ilchulbong's cliff to Seopjikoji's low headland with its white lighthouse and the lone Seonbawi rock, a second haenyeo by her float<br>- north (right): the coastal plain runs on through Jongdal-ri's houses and the northeast coast's wind turbines, below a row of oreum with Darangshi's flat crater top<br>- ground: a haenyeo's bulteok with float and net and a second choga with its jeongnang (scene only), tangerine orchards behind basalt walls, bangsatap, dol hareubang, grazing horses, silver grass; the board's own walls and grass clumps are wrapped so the strip keeps them whole |

## Rules the owner set

- **One design step at a time.** Show one change, get feedback, then move on.
- **Colors:** solid browns and honey. Nothing greenish, so pines are slate blue.
- **Regions:**
  - Each region keeps the Seoul art style.
  - Each region gets its own season and time of day.
  - Each region gets real landmarks drawn accurately: the flag needs its trigrams, and the fortress must look like Bukhansanseong.
  - **Taegeuk:** red on top, blue on the bottom, split by a roughly horizontal S-curve. Don't rotate it so it reads as a left/right split.
  - Buildings must form a layout that makes sense (a village has streets, walls and rows), not a scattered cluster.
  - Every object must read as one clear thing. No ambiguous strips that could be a wall, a railing or a lantern.
  - **Real geography:** landmarks that sit in different places in real life stay apart (Busan Tower on Yongdusan, Gamcheon on its own mountain).
  - **Depth:** distant things are smaller and hazier, and layers read back to front. Buildings have volume (side faces, rooftops, shaded gaps), never flat tiles pasted onto a slope.
  - **Grounded:** every building stands on land that connects to its surroundings (a shore, a plain, a slope), never on a slab floating on the water. Shores are drawn as one rough rock strip with surf, not rows of separate balls.
  - **Trees look like trees:** a trunk, branches and single leaves with fruit hanging among them, not a blob with dots pasted on.
- **Kkul has weight:**
  - The checkpoint he stands on is pressed.
  - He casts a shadow onto its top.
  - He walks from checkpoint to checkpoint.

## Geometry (SVG units)

### Checkpoint
- **Top:** an ellipse with rx 34, ry 29.
- **Side:** depth 9, drawn as the same ellipse 9 lower plus a rectangle.
- **Shadow:** an ellipse offset to the right and down, about +5, +17.
- **Icons:** squashed with `scale(1, 0.86)`.
- **Pressed:** the top sinks so only about 3 of the side shows.
- **Region stamp:** rx 44, ry 37, depth 12.

### Current checkpoint
- **Progress ring:** rx 50, ry 43, stroke 7, honey arc.
- **Colors:**

| Part | Light | Dark |
|---|---|---|
| Top | `#7A5236` | `#8A6040` |
| Side | `#573A25` | `#5E3F2A` |

- **Kkul's shadow on the top:** `#2E1D10` at 35% opacity, clipped to the top.

### Trail Kkul (100-unit box, drawn at scale 0.9 on a checkpoint)
- **Body:**
  ```
  M50 19.8C55 20.33 67.05 29.92 75.42 42.29C79.6 48.48 81 49.36 81 55A31 31 0 0 1 19 55C19 49.36 20.4 48.48 24.58 42.29C32.95 29.92 45 20.33 50 19.8Z
  ```
- **Shading:** the body in shade `#DB8300`, then a lit copy in `#F5A014` shifted by (-5, -3) and clipped to the body. The light comes from the upper left.
- **Shine:**
  ```
  M38 33C44 26 54 25 58 29.5C52 29.5 44 33 40 40Z
  ```
  in `#FFC247`.
- **Eyes:** ellipses at (38, 64.5) and (57.5, 64.5), in ink `#3B2A1E`.
- **Blush:** at (30.5, 72.5) and (64.5, 72.5), in `#FF8A5C`.
- **Smile:**
  ```
  M43.7 73.5Q47.5 76.9 51.3 73.5
  ```
- **Feet:**
  - left: ellipse (34, 83.4), rx 8.4, ry 5.4, rotated -20°;
  - right: ellipse (66, 83.8), rx 9, ry 5.8, rotated +20°;
  - each has a lighter inner oval.
- **Walk cycle (planned, not yet designed):**
  - the lifted foot rises 2.5–3;
  - the body tilts ±3°;
  - the body rises 1.5 as the feet pass;
  - about ⅓ s per step.

## Region palettes (light → dark)

| Part | Seoul | Bukhansan | Jeonju | Gyeongju | Busan | Jeju |
|---|---|---|---|---|---|---|
| Sky bands | Peach sunset | Dawn: lavender `#B9B4D4`, rose `#E3BDB6`, cream `#F5D8BC` | Twilight: plum `#B07C9C`, rose `#DE9EA2`, apricot `#F3C59A` | Winter morning: periwinkle `#A9B6D9`, lilac `#D7C0D6`, peach `#F4D8C6` | Midday: blue `#8FB5EA`, `#ADC9F1`, `#CEDDF6`; sea `#78A2E4` / `#628FDA` | Golden hour: apricot `#EDBC8C`, gold `#F3D09C`, cream `#F8E2B6`; sea lavender `#B8B6D4` / `#A9A8CB` |
| Trail ground | `#EFCF9E` | `#E9C391` | `#ECC9A0` | Snow `#F5ECE6`, drifts `#EBDFDA` / `#E0D1CF` | Sand `#F2D7A8`, drifts `#E8C995` / `#DEBB86` | Straw field `#EFD29A`, patches `#E7C68A` / `#DDB878` |
| Trees | Cherry blossom `#F2B6C3` | Maple `#E8714E` / `#F09A5C` / `#D9573E` | Crape myrtle `#D8578A` / `#E97FA6` / `#C04476` | Snowy slate-blue pines `#4F5C88`, persimmons `#F2892A` | Slate trees `#5E6E9E`; parasols honey `#F5B23A`, coral `#F07A62`, blue `#7FA8E4` | Tangerine trees: wine-brown leaves `#5E4250` / `#4A3240` / `#7A5664`, fruit `#F39A2B`; silver grass plumes `#FBEBCB` |
| Night | Navy `#1B1D3A` to `#363559`, honey-lit windows | Same navy; the gate glows `#F2C57A` | Same navy; lanterns, hanok and cathedral windows glow `#F5B23A` | Same navy; the sun becomes a moon, snow turns lavender `#9496C0`, temple, palace, observatory and lantern glow `#F5B23A` | Same navy; bridge lights along deck and cable, tower, lighthouse and every window glow `#F5B23A` | Same navy; the sun becomes a moon, Hallasan snow turns lavender `#8F8FB8`, choga and town windows glow `#F5B23A` |
| Landmarks | — | Granite `#B9A3B3`, stone wall `#E3D6CF` | Brick `#C2674C`, slate domes `#6F6C8C`, tile roofs `#4E4552`, hanok walls `#F7EAD6` | Observatory stone `#DCC3A4`, granite `#DCCDC4`, tumuli grass `#CFAC82`, ice `#C9D2EA`, roof snow `#FFFBF7` | Bridge white `#F6F7FC`, Gamcheon coral `#EF9C82`, honey `#F4C66E`, sky `#94B8E6`, pink `#F1B5C0`, brick `#D9765E`, tan `#CFAA80`, tanks `#4F78BE`, lighthouse `#DD4B3C` | Hallasan haze `#D9B4AC`, Seongsan rock `#B98478` and grass `#D9AD7C`, basalt `#4F4349`, thatch `#DDB477`, dol hareubang `#9A8F92`, horse `#A86A44`, haenyeo float `#F47A2A` |

The honey checkpoints are the same in both modes: top `#F7A21B`, side `#C46F00`.
