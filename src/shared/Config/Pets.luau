--!strict
-- Pets and eggs (concept 7.9, 8.3, 8.5). Startwerte, ✅ unless noted. The pet inventory start
-- size is Config.Data.InventorySize (part of the save format).

local Pets = {
	-- One egg every 5 zones: egg k sits in zone EggZones[k].
	EggZones = table.freeze({ 1, 5, 11, 15, 21, 25, 31, 35, 41, 45 }),
	LaunchEggCount = 2,
	-- Egg price: EggPriceBalls full balls of the egg's zone.
	EggPriceBalls = 3,

	-- Bonus of the common pet in egg k: CommonBonusBase * CommonBonusGrowth^(k - 1).
	CommonBonusBase = 0.1,
	CommonBonusGrowth = 2,
	-- Bonus per rarity relative to the common pet of the same egg.
	RarityPower = table.freeze({
		Common = 1,
		Uncommon = 1.5,
		Rare = 2.2,
		Epic = 3.5,
		Legendary = 7,
	}),

	-- Hatch chances in percent. LuckOdds apply while the free luck boost runs (🟦, 8.5).
	Odds = table.freeze({
		Common = 60,
		Uncommon = 25,
		Rare = 10,
		Epic = 4,
		Legendary = 1,
	}),
	LuckOdds = table.freeze({
		Common = 55,
		Uncommon = 25,
		Rare = 10,
		Epic = 8,
		Legendary = 2,
	}),

	-- Secret pet (Golden Yeti): 1 in 10,000 per hatch, in every egg from SecretPetFromEgg on
	-- (eggs of world 2 and later), SecretPetPower times the Legendary pet of its egg.
	SecretPetChance = 1 / 10000,
	SecretPetFromEgg = 3,
	SecretPetPower = 3,

	-- Variants. Frosty: 1 in 50 at hatch, +50 % bonus. Gold: 5 equal pets, double bonus.
	-- Rainbow (later): 5 gold pets, five times the bonus.
	FrostyChance = 1 / 50,
	FrostyBonus = 0.5,
	MergeCount = 5,
	VariantMultipliers = table.freeze({
		normal = 1,
		gold = 2,
		rainbow = 5,
	}),

	-- Equip slots: start, +1 at zone 10, +1 at zone 20, +3 with the game pass, at most 8.
	SlotsStart = 3,
	SlotsByZone = table.freeze({
		table.freeze({ Zone = 10, Slots = 1 }),
		table.freeze({ Zone = 20, Slots = 1 }),
	}),
	SlotsGamepass = 3,
	SlotsMax = 8,

	-- Inventory expansion with coins (❓ Q11, Development decides; concept default): +10 slots
	-- for the value of 10 full balls of the highest unlocked zone, up to 150 slots.
	InventoryExpansionSlots = 10,
	InventoryExpansionPriceBalls = 10,
	InventoryExpansionMax = 150,
	InventoryGamepassSlots = 100, -- Big inventory game pass (9.2)

	-- Pet catalogue (concept 7.9, appendix "Pet-Katalog", English names from the appendix "Englische
	-- Namen"). The key is the pet's `kind` in the save format (sim.pets[uid].kind, ADR 0003), so a
	-- key is never renamed. Egg 1 only in the Vertical Slice; Egg 2 comes with #103 (ADR 0013).
	Catalogue = table.freeze({
		SnowHare = table.freeze({ Name = "Snow Hare", Egg = 1, Rarity = "Common" }),
		AlpineChough = table.freeze({ Name = "Alpine Chough", Egg = 1, Rarity = "Uncommon" }),
		Marmot = table.freeze({ Name = "Marmot", Egg = 1, Rarity = "Rare" }),
		RedFox = table.freeze({ Name = "Red Fox", Egg = 1, Rarity = "Epic" }),
		SnowyOwl = table.freeze({ Name = "Snowy Owl", Egg = 1, Rarity = "Legendary" }),
	}),

	-- Server-written player attributes (ADR 0013). MultiplierAttribute is the interface to selling
	-- (#38): 1 + the bonuses of the equipped pets, written on every server on load and after every
	-- equip change. The others are the client contract of the pets window and the followers.
	MultiplierAttribute = "PetMultiplier",
	Attributes = table.freeze({
		Inventory = "PetInventory", -- "<uid>:<kind>:<0|1>;..." (PetCodec)
		Equipped = "PetEquipped", -- "<uid>:<kind>;..." (PetCodec), read by every client
		Slots = "PetSlots", -- equip slots now
		InventorySize = "PetInventorySize", -- how many pets fit
	}),

	-- Equipped pets following their player (concept 7.9 Spielraum "Laufverhalten", "vereinfachte
	-- Darstellung fremder Pets", ADR 0003 R2). The pets show the meshes of `Models` below; the
	-- placeholder shapes remain as the fallback while a mesh loads or when it is missing (#172).
	-- Distances in studs, rates per second. Not design values, look and feel only.
	Follow = table.freeze({
		-- PlaceRole values where pets follow. The Lobby joins with #103; never the Arena (15.10).
		Roles = table.freeze({ Simulator = true }),
		BackDistance = 5, -- behind the character
		Spacing = 3.5, -- side by side
		RowDepth = 3, -- between rows when more pets than PerRow are equipped
		PerRow = 3,
		Sharpness = 10, -- how fast a pet closes the gap (1 / s, exponential smoothing)
		SnapDistance = 60, -- further than this from its place: jump there (teleport, respawn)
		BobHeight = 0.3,
		BobSpeed = 4, -- radians per second
		-- Own pets: the full mesh, a name label, every frame. OwnBodySize and OwnHeadSize are the
		-- placeholder (body and head), still used by the fallback.
		OwnBodySize = 2,
		OwnHeadSize = 1.2,
		LabelMaxDistance = 40,
		-- Pets of other players (R2): the light mesh, no label, no bob, a lower update rate, hidden
		-- far away. ForeignBodySize is the placeholder (one part), still used by the fallback.
		ForeignBodySize = 2,
		ForeignUpdateRate = 10,
		ForeignMaxDistance = 150,
	}),

	-- Pet models (#172, ADR 0013): the petkit meshes uploaded under the group Materiavis. The own
	-- pet shows the full mesh (2'950 triangles), pets of other players the light mesh (600
	-- triangles, #134); both use the same texture. Asset IDs from the owner's comments on #172
	-- (2026-12-15), never typed from memory.
	--
	-- The client does not load these assets by script: tools/pets builds one template MeshPart
	-- per pet and version from this table into PetFollowController/PetTemplates.rbxmx, and the
	-- client clones them. After every change of an ID, Centre or Size here run
	--   lune run tools/pets/buildtemplates
	-- and commit the file; the tests fail when it is stale.
	Models = table.freeze({
		-- Turn of the mesh around the up axis so that its front looks where the pet walks. petkit
		-- builds the front along +Z, Roblox looks along -Z; 180 assumes the Studio importer keeps the
		-- glTF axes (to be confirmed by the playtest; 0 if the pets look backwards).
		YawDegrees = 180,
		LabelGap = 0.5, -- name label this far above the top of the mesh box
		-- Per catalogue key:
		--   MeshIds    Which of the two uploaded meshes is full and which is light is NOT verified:
		--              the upload comment lists two IDs per pet without the assignment. Provisional:
		--              first = Full, second = Light. To swap a pet, swap the two numbers on its line;
		--              then run the generator. It is settled by eye (playtest screenshots, then the
		--              owner's Studio check): the full mesh has 2'950 triangles and sparkles.
		--   TextureId  Optional. Without it the pet gets no template and shows its placeholder.
		--   Full/Light Box of that version as petkit built it, in studs and petkit axes (x right,
		--              y up, z front), from the POSITION bounds of the .glb files (rebuilt with
		--              tools/petkit/bauen2.py at 5ce5365; body sizes equal the table in PR #173).
		--              Centre: box centre relative to the pet's origin (bottom centre of the body).
		--              A MeshPart sits at its box centre and the full box is larger (sparkles), so
		--              pets are placed by the origin, not by the box. Size: Size and InitialSize of
		--              the template MeshPart. These values belong to the uploaded files: a re-upload
		--              of a rebuilt pet needs new ones.
		Kinds = table.freeze({
			SnowHare = table.freeze({ -- petkit: schneehase
				MeshIds = table.freeze({ Full = 78386517738327, Light = 137152247094089 }), -- UNVERIFIED order
				TextureId = 123615379696630,
				Full = table.freeze({
					Centre = table.freeze({ 0, 1.125, 0 }),
					Size = table.freeze({ 1.448, 2.25, 1.405 }),
				}),
				Light = table.freeze({
					Centre = table.freeze({ 0.008, 1.116, -0.008 }),
					Size = table.freeze({ 1.433, 2.225, 1.39 }),
				}),
			}),
			AlpineChough = table.freeze({ -- petkit: bergdohle
				MeshIds = table.freeze({ Full = 116321373498536, Light = 109616349209657 }), -- UNVERIFIED order
				TextureId = 133721767808905,
				Full = table.freeze({
					Centre = table.freeze({ 0, 1.125, 0 }),
					Size = table.freeze({ 1.443, 2.25, 2.127 }),
				}),
				Light = table.freeze({
					Centre = table.freeze({ -0.016, 1.12, 0 }),
					Size = table.freeze({ 1.421, 2.241, 2.127 }),
				}),
			}),
			Marmot = table.freeze({ -- petkit: murmeltier
				MeshIds = table.freeze({ Full = 80332873070759, Light = 122775866615678 }), -- UNVERIFIED order
				TextureId = 134036400049977,
				Full = table.freeze({
					Centre = table.freeze({ 0.001, 1.125, 0 }),
					Size = table.freeze({ 2.201, 2.25, 1.942 }),
				}),
				Light = table.freeze({
					Centre = table.freeze({ -0.005, 1.127, -0.001 }),
					Size = table.freeze({ 1.489, 2.251, 1.923 }),
				}),
			}),
			RedFox = table.freeze({ -- petkit: rotfuchs
				MeshIds = table.freeze({ Full = 94219900878669, Light = 108176797592646 }), -- UNVERIFIED order
				TextureId = 90253966642445,
				Full = table.freeze({
					Centre = table.freeze({ -0.095, 1.238, 0 }),
					Size = table.freeze({ 2.798, 2.477, 2.243 }),
				}),
				Light = table.freeze({
					Centre = table.freeze({ 0.01, 1.127, 0 }),
					Size = table.freeze({ 2.003, 2.247, 2.245 }),
				}),
			}),
			SnowyOwl = table.freeze({ -- petkit: schneeeule
				MeshIds = table.freeze({ Full = 123170943204366, Light = 131922444164130 }), -- UNVERIFIED order
				TextureId = 118337064874259,
				Full = table.freeze({
					Centre = table.freeze({ 0, 1.174, 0 }),
					Size = table.freeze({ 2.196, 2.349, 1.716 }),
				}),
				Light = table.freeze({
					Centre = table.freeze({ 0.002, 1.125, 0.008 }),
					Size = table.freeze({ 1.316, 2.251, 1.693 }),
				}),
			}),
		}),
	}),
}

return table.freeze(Pets)
