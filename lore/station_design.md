# Fracture Wars: Forward Station — Game Design Doc

Dec 17, 2026 · @William Fitzimmons

A 2D side-on station management game, in the style of Fallout Shelter, where the player runs an Aethori forward operating base and medical centre in the Fracture Wars. Built by Claude Code in Godot, phone first.

## Pitch and core loop

You command Dawnward, an Aethori forward station just behind the front line: you patch up the wounded, keep escort fighters flying, host envoys and hold prisoners, while the Conclave sends you new modules that dock and grow the station.

**Pillars**

- **A station you can read at a glance:** a side-on cross-section, like Fallout Shelter, where every room and crew member is visible and busy.
- **Growth you watch arrive:** each upgrade is a real module flown in from the Aethori and docked on screen, not a menu tick.
- **Medicine under pressure:** the station is a medical centre first, and triage after a battle is the heart of the game.
- **Diplomacy and hard choices:** envoys, prisoner transfers and strange offers force decisions with lasting consequences.
- **Canon that matters:** everything sits inside the Fracture Wars universe of *The Deep*, and the universe bible wins any disagreement.

**Core loop**

1. **Battle wave:** a nearby fight sends in wounded, damaged fighters and sometimes prisoners.
2. **Triage and repair:** assign medics and engineers, manage power, air and supplies, and keep the station stable.
3. **Visitors:** envoys, transfers and traders arrive; each brings a choice.
4. **Earn:** completed treatments, repairs and missions earn Conclave credits, materials and reputation.
5. **Order and dock:** spend on new modules or upgrades; the Aethori deliver them, and you choose where they dock.
6. **Bigger waves:** a larger station attracts harder fights, more important visitors and, between chapters, a move to a new front.

A session on the phone should fit in 5 to 15 minutes, with timers that keep running while the app is closed.

## Setting and lore

The game is set during the war between the Varek Sovereignty and the Aethori Conclave, in the universe of *The Deep*, the first book of the Fracture Wars trilogy.

**Canon rules for Claude Code**

- The universe bible is the source of truth. Put a copy in the repo at `/lore/universe_bible.md` and read it before writing any lore, dialogue or names. If this doc and the bible disagree, the bible wins.
- Anything marked **(proposed)** in this doc is new and still needs Will’s approval before it becomes canon.
- Never explain the 11 second transmission, the Vorn retreat or the Deep itself. They are kept for book 2 and beyond, so the game hints and never answers.
- The book one chapter timeline is being reworked, so don’t build story beats on it.

**Factions**

| Faction | Who they are | At the station |
| --- | --- | --- |
| Aethori Conclave | Your side. Fragile, agile ships built around Resonants, who can take Deep-strike wings into the Deep | Sends modules, orders, officials and wounded |
| Varek Sovereignty | The main enemy: purely offensive and focused on power, with heavy armoured fighters and huge capital ships | Raids, prisoners, and envoys for prisoner exchanges |
| Shaelian Courts | Neutral brokers; the Court of Vel has sided with the Varek | Brokers trades and transfers; Vel wants its “traitors” back |
| Draal Continuum | Precise synthetic minds whose drone swarms arrive uninvited; each unit is itself a mind | Unsettling envoys with generous, morally grey offers |
| The Unbound | Raiders and scavengers who pick off stragglers and strip wrecks | Smugglers, black-market traders and raids |
| Vorn Enclosure | Once a great empire, now sealed off from all trade and contact since the 11 second transmission | Never seen. Only ruins and unexplained signals nearby |

Some ruins are instead older and grander Vraethi ruins, with different architecture. The Deep is felt rather than shown: instrument glitches and faint echoes near certain places.

**Characters who belong here**

- **Ilith:** the ship’s mind of the Aethori capital ship *Evenfall*, dry, warm and watchful. She speaks to the station whenever *Evenfall*’s carrier group is in range. Her voice and lines come from the desk companion character pack, so she sounds the same everywhere.
- **Tavin of Vel and Shallow squadron:** Shaelian escort pilots, numbered Shallow 1 to 6, who fly for the Aethori but can’t go into the Deep. This game is set in a different region of space from the dogfighter, so they appear only as a cameo during the campaign, such as a stopover for repairs.
- **Velora’s Deep-strike element:** an Aethori strike force that Shallow escorts. It may appear alongside Shallow in the same cameo.

**Canon this game can use directly**

- Captured pilots can be held in a Varek labour sentence at a Verath mine, released in a quick prisoner transfer, dumped on a dead world, or freed by a Draal raid in exchange for organic brain scans. The station is where those transfers and returns happen.
- Every capital ship has its own mind, and its fighters carry linked shards of it. A downed enemy shard raises the bible’s question about weaponising sentient beings.

## The station

The station is a mobile Aethori forward operating base and medical centre: it sits a safe distance behind the front, catches what the fighting sends back, and moves only when the war moves.

- **Forward operating base:** a hangar and repair yard for escort fighters, a staging point for strike forces, and a comms and intel post.
- **Medical centre:** the first stop for wounded pilots, crews and rescued civilians, and the place enemy prisoners get treated before transfer. Medicine is the station’s main job and main source of income.
- **Diplomatic ground:** being behind the lines and partly neutral by role, it is where envoys meet and where prisoner exchanges happen.
- **Mobile, rarely:** the station stays parked through a campaign chapter and relocates between chapters as the front shifts (see Campaign and relocations).

**Aesthetic (proposed, check against the bible):** Aethori ships are light and agile, so the station should look the same way: slim modules on a long spine, more like a lattice than a fortress. Varek visitors should look heavy and armoured next to it, so faction is readable at a glance.

**Station name:** Dawnward. Folder name in code: `forward_station`.

## Station layout

The station is drawn side-on: a long central spine carries crew, power and air, and modules dock above and below it on a grid of ports.

*Diagram: New modules dock onto free ports around a central spine (station cross-section · side-on, example layout)*

Modules attach only to free ports next to existing ones, so the player decides how the station grows. The spine extends automatically as modules are added at its ends.

## Modules and Aethori deliveries

The station grows one docked module at a time: you requisition a module from the Conclave, a tug brings it in, and you choose which free docking port it attaches to.

**How a delivery works**

1. **Requisition:** pick a module in the requisition screen and pay its cost in credits and materials.
2. **In transit:** a timer shows the convoy’s arrival. It can be sped up with the premium currency.
3. **Arrival:** an Aethori tug flies in from the edge of the screen with the module in tow, sometimes with a fighter escort.
4. **Choose a port:** free docking ports glow and the player drags the module to one. Some modules need a particular kind of port, such as an outer hull port for the hangar.
5. **Dock and connect:** a short docking animation, then a connection timer while crew link power and air.
6. **Online:** the module starts at level 1 and can be upgraded in place to levels 2 and 3.

Rules: matching modules docked side by side merge into a wider room, up to 3 wide, which works better than separate ones, as in Fallout Shelter. Every new module raises power and air demand. A convoy may be threatened by raiders, which becomes an escort event, but a paid delivery is never lost.

**Modules (proposed list)**

| Module | What it does | Staffed by | Upgrades add |
| --- | --- | --- | --- |
| Command deck | Starting module: orders, alerts and the station mind’s core | Officers | More visitors at once, faster decisions |
| Reactor | Makes power for everything else | Engineers | More output, fewer faults |
| Life support | Recycles air and water | Engineers | Capacity for more crew and patients |
| Triage bay | Assesses incoming wounded and sorts them by urgency | Medics | More beds, faster sorting |
| Surgical theatre | Treats serious injuries | Surgeons | Harder cases, fewer complications |
| Recovery ward | Patients heal over time before returning to duty | Medics | More beds, faster recovery |
| Isolation ward | Contains outbreaks and unknown conditions | Medics | Safer containment |
| Hangar and repair yard | Docks, repairs and rearms escort fighters | Engineers, flight crew | More fighter bays, faster turnaround |
| Stores | Holds rations, medical stock and materials | Logistics | More storage |
| Fabricator | Turns salvage into parts and materials | Engineers | Faster output, rare parts |
| Crew quarters | Raises the crew cap | None | More bunks |
| Mess | Feeds the crew and lifts morale | Cooks | Bigger morale boost |
| Brig | Holds prisoners safely | Security | More cells, lower escape risk |
| Envoy suite | Hosts visiting delegations | Officers | More important visitors |
| Comms and intel | Listens to enemy ship minds and warns of raids | Analysts | Earlier warnings, better intercepts |
| Point defence | Shoots down raiders and missiles | Security | Range and fire rate |
| Resonant berth | Lets Deep-strike wings stage here | Resonant crew | Unlocks bigger operations |

## Crew, resources and the station mind

The crew are the station’s most limited resource: every module needs hands, and every hand gets tired.

**Crew**

- Each crew member has a name, a species, a role (officer, engineer, medic, surgeon, security, analyst, logistics, cook, Resonant) and a skill level from 1 to 5.
- They walk between rooms, use lifts on the spine, and visibly work, rest or panic, as in Fallout Shelter.
- **Fatigue and morale:** long shifts and bad events lower both, and the mess, rest and good outcomes raise them. Low morale slows work and can lead to transfer requests.
- **New crew** arrive with modules, as recovered patients who choose to stay, or as Conclave postings.
- Crew can be injured in raids and treated in your own medical bays.

**Resources**

| Resource | Comes from | Spent on |
| --- | --- | --- |
| Power | Reactor | Every module; shortages shut rooms down by priority |
| Air and water | Life support | Crew, patients and prisoners |
| Medical stock | Deliveries, Fabricator, traders | Treatments and surgery |
| Rations | Deliveries, traders | Crew, patients and prisoners |
| Materials | Salvage, Fabricator, deliveries | Repairs, upgrades, module costs |
| Conclave credits | Treatments, repairs, missions, transfers | Requisitions and upgrades |
| Intel | Comms and intel, prisoners, envoys | Raid warnings, better deals, story choices |
| Faction standing | Your choices | Unlocks visitors, prices and story branches |

**The station mind: Oriel**

Canon says every capital ship has its own mind, so the station gets one too: a smaller sister mind that runs the station and talks to the player. It warns of incoming casualties, comments on choices, and is never in charge of decisions. When *Evenfall*’s group is in range, Ilith joins on comms, and the two minds’ different manners are part of the fun. Oriel is charming and hospitable, with steel underneath. She delivers Aethori mercy to Varek envoys with a smile, which makes her quietly terrifying, and her warmth plays against Ilith’s dry, battle-focused manner.

## Visitors

Visitors are where the story happens: each one docks, walks to the right room, and asks for something that costs you whichever way you answer.

| Visitor | From | What they want | The choice |
| --- | --- | --- | --- |
| Wounded transport | Aethori | Beds for casualties from the last fight | Who gets surgery first when beds run short |
| Conclave official | Aethori | An inspection, a quota or a priority order | Obey, bargain, or quietly put your patients first |
| Varek parley envoy | Varek | A prisoner exchange under a truce flag | Which prisoners to trade, and whether to trust the terms |
| Shaelian broker | Shaelian Courts | To broker a transfer or a trade for a fee | Pay for safety and speed, or risk going direct |
| Vel emissary | Court of Vel | A Shaelian pilot on your crew handed over as a traitor | Protect them and anger Vel, or give them up |
| Draal envoy | Draal Continuum | Brain scans, medical data or a prisoner, for generous help | Take the help and its moral price, or refuse |
| Unbound trader | The Unbound | To sell salvage, black-market stock or information | Cheap supplies with strings, or a raid if you turn them away |
| Downed pilot returned | Any | A home after captivity, a dead world or a Draal raid | Treat and debrief them, and maybe gain crew |
| Strike force staging | Aethori | Hangar and berth space before a Deep strike | Give up capacity now for rewards later |

**Prisoner transfers**

- Prisoners arrive after battles or from Aethori patrols. They need a brig cell, air, rations and sometimes treatment.
- They can be held, exchanged, handed to the Conclave, or kept for intel through the Comms and intel module. Canon: the Aethori give prisoners maximum comfort and mercy. It looks kind, but it is really a taunt, the most disrespectful thing they can do to the Varek. Good cells, food and care cost resources, and Varek envoys react to how well their people were kept. Intel comes from talking and time, never force.
- A transfer is a timed event. The envoy docks, both sides walk prisoners to the airlock, and things can go wrong: a prisoner bolts, an envoy changes terms, or a raid hits mid-swap.
- Your own captured pilots come back through these exchanges, using the same capture outcomes as the dogfighter design.

**Lasting consequences:** choices shift faction standing, change who visits next, and some are remembered across chapters, such as giving up a pilot to Vel.

## Threats and events

The station is behind the lines but not safe, and events keep the player reacting between the calmer stretches.

| Event | What happens | How you handle it |
| --- | --- | --- |
| Casualty surge | A big battle sends far more wounded than you have beds for | Triage, overtime shifts, call in favours |
| Varek raid | Fighters or a boarding party strike the station | Point defence, security crew, escort fighters scramble from the hangar |
| Unbound raid | Raiders hit a convoy, the stores or the docking ports | Defend, pay them off, or trade with them |
| Hull breach | A module loses pressure and crew must seal it | Engineers to the room, evacuate patients |
| Power failure | The reactor trips and rooms shut down by priority | Choose what stays lit, send engineers |
| Outbreak | An unknown illness arrives with a patient | Isolation ward, quarantine choices |
| Prison break | Prisoners try to escape during a fault or a transfer | Security crew, lock-downs |
| Intercepted orders | Comms and intel hears an enemy ship mind plan a strike | Prepare early, or warn the fleet for a reward |
| Something wrong | Near Vorn or Vraethi ruins, instruments glitch and chatter breaks up | Nothing to fix. Never explained, always felt |

Warnings come first where it’s fair: Comms and intel gives more notice as it is upgraded, so investment changes how events feel. Nothing is ever lost because the app was closed; offline time can only bring arrivals and gentle wear, never a raid.

## Campaign and relocations

The campaign is a series of chapters, each at a different front, and the station moves only between chapters, so each move feels like an event.

**A chapter**

- Starts with the station arriving at a new front, with a goal from the Conclave such as “treat 200 casualties” or “support the offensive on a named world”.
- Builds through battle waves, visitors and events, with a few hand-written story visitors mixed into generated ones.
- Ends with a big set piece, such as a major battle’s casualty surge, a high-stakes prisoner exchange or a Varek strike on the station, then the order to move.

**Relocating**

- The station travels through normal space, escorted by *Evenfall*’s fleet, so every move is slow, visible and vulnerable.
- Before moving, the player secures loose ends: patients discharged or kept aboard, prisoners transferred, visitors sent home. What you leave behind affects standing.
- The move is a short, tense escort sequence: Varek or Unbound forces may try to intercept, and Ilith is on comms throughout because *Evenfall* is with you.
- After arriving, the station keeps every module, and the new front brings new visitors, hazards and planets in the background.

**Endless mode:** after the campaign, an open-ended mode keeps generating waves and visitors at the last front.

## Economy and real-money purchases

Upgrades are paid for with in-game currency earned by playing, and a real-money option sells time and cosmetics, never power that can’t be earned.

**Two currencies**

| Currency | How you get it | What it buys |
| --- | --- | --- |
| Conclave credits | Treatments, repairs, missions, transfers | Modules, upgrades, crew postings |
| Conclave Favour | Small amounts from milestones and events; bought with real money | Faster deliveries and timers, cosmetic skins, extra save slots |

**Rules for the real-money side**

- Everything that affects play can be earned without paying; paying only saves time.
- No loot boxes or random paid rewards. Every purchase says exactly what you get.
- Story choices and canon content are never sold.
- A paid item is never lost: not to raids, failed convoys or relocations.
- Prices and the store screen are data-driven, so they can be tuned without code changes.

**Platform notes**

- **Android:** digital purchases on Google Play go through Google Play Billing, which Godot supports through a plugin. Purchases are checked and restored on reinstall.
- **Pop!\_OS PC:** desktop stores handle in-app purchases differently, so the first PC build ships with the real-money store turned off behind a build flag. Selling the PC version as a one-off purchase is an option later.
- The store is the last feature built, after the game is fun without it.

## Build plan for Claude Code

Claude Code builds the game in Godot 4 with GDScript, targeting Android first (Will’s Nothing Phone (4a) Pro) and a Pop!\_OS Linux PC build second, with each milestone playable on the phone.

**Technical rules**

- **Engine:** the current stable Godot 4 release, GDScript only, 2D scenes.
- **Simulation apart from the view:** all game rules live in plain scripts under `scripts/sim/` that tick once per game second and never touch nodes. Scenes only draw the state. This keeps the logic testable and makes offline catch-up easy.
- **Data-driven content:** modules, visitors, events, dialogue and prices live in JSON under `data/`, so lore and balance change without code changes.
- **Saving:** JSON saves in Godot’s user folder, autosaved often. On launch, offline time is simulated in fast-forward with the safe rules from Threats and events.
- **Touch first:** landscape only, with pinch to zoom and drag to pan, tap rooms and crew, drag crew to assign. Mouse and keyboard work the same way on PC.
- **Placeholder art first:** clean flat shapes and colour-coded rooms until the game is fun, then a painted art pass.
- **Tests:** unit tests for the simulation with the GUT add-on, run before each commit.

**Repo layout**

```
forward-station/
  CLAUDE.md              rules for Claude Code: canon rules, stack, current milestone
  lore/
    universe_bible.md    copy of the Fracture Wars universe bible (source of truth)
    station_design.md    this doc, exported as Markdown
    ilith_pack.md        Ilith's character pack from the desk companion
  data/                  modules, visitors, events, dialogue, store items (JSON)
  scripts/sim/           game rules, no scene code
  scripts/view/          scene and UI scripts
  scenes/                station, rooms, crew, UI
  art/  audio/
  tests/
```

**Milestones**

1. **Setup:** Godot project, Android export running on the phone, Pop!\_OS export, `CLAUDE.md` and the lore folder in place.
2. **Station frame:** the spine, docking ports and placeholder modules, with pan and zoom on the phone.
3. **Crew and resources:** crew who walk and work, power and air ticking, save, load and offline catch-up.
4. **Medical loop:** casualty waves, triage, surgery and recovery that earn credits. This is the first build that should be fun.
5. **Aethori deliveries:** requisitions, the tug flying in, choosing a port, docking, merging rooms and upgrades.
6. **Visitors and prisoners:** data-driven dialogue, the brig, prisoner transfers and faction standing.
7. **Threats and events:** raids, breaches, outbreaks, power failures and intercepts.
8. **Minds and lore:** the station mind and Ilith’s lines, story visitors and the painted art pass.
9. **Campaign:** chapters, set pieces and escorted relocations.
10. **Store and release:** Play Billing, restore purchases, Pop!\_OS build polish.

**First prompt to give Claude Code:** “Read CLAUDE.md and everything in lore/. Then do milestone 1 only, and tell me how to install the debug build on my phone.”

## Open questions

- [ ] Game title and the station’s name - Decided: the game is Fracture Wars: Forward Station and the station is Dawnward.
- [ ] The station mind’s name and personality, and how it differs from Ilith - Decided: Oriel, the charming host with steel underneath.
- [ ] Phone orientation: landscape (better for a long spine) or portrait (like Fallout Shelter)? Landscape defo
- [ ] Does the universe bible already say how the Aethori treat prisoners, and what their architecture looks like? Not covered, but canon is maximum comfort and mercy to prisoners, since it’s the most disrespectful to the Varek. (Seems nice but really a taunt)
- [ ] Can a station really be taken through the Deep, or does relocation need another method? Station is relocated through normal space, but escorted by Evenfall’s fleet.
- [ ] Name and price range for the premium currency - Decided: Conclave Favour. Pack prices still to set, roughly £0.99 to £19.99.
- [ ] Art style for the final pass: pixel art, flat vector or painted? Painted I think?
- [ ] Does this game share a timeline with the dogfighter, so Tavin’s capture and return can happen at your station? I think we’ll go no, we’re in a different region of space + maybe a cameo during the campaign.

I think maybe we make the android app with Grok bot to make the .APK - then the Linux version with Claude code
