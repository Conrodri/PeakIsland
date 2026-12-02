# PeakIsland — Catalogue des 48 cartes (premier concept)

Source de vérité du contenu v1. Les fichiers de `data/` sont une transcription de ce document (tâches T10 et T10b de `PLAN.md`). Le modèle technique est dans `ARCHITECTURE.md` (noté « ARCHI §n »).

Le jeu a 48 cartes. Le livre a **20 pages numérotées** (une par carte numérotée, §2.7) et **45 emplacements libres**. **But du jeu : remplir les 20 pages.** Dans les tableaux ci-dessous, la colonne « N° » est l'ordre du catalogue, pas le numéro de page.

## 1. Vocabulaire

**Mode** (ARCHI §5.1) — il n'y en a que trois :

| Mode | Signification | Réglage |
|---|---|---|
| **Consommable** | Chaque usage en détruit un exemplaire | `charges = 1` (empilable) |
| **Durée** | La carte disparaît N minutes après son obtention ; usages illimités entre-temps. Exception « en main » : le temps ne court que pendant que la carte est équipée, il est figé quand elle est rangée (Torche) | `lifetime_s > 0` (+ `lifetime_while_equipped = true`) |
| **Définitive** | Ne se consomme jamais, usages illimités | `charges = 0`, `lifetime_s = 0` |

Un **matériau** est une carte sans usage direct (`use_mode = NONE`) : elle sert d'ingrédient, de monnaie ou d'objet de quête, et disparaît quand une recette, un échange ou un PNJ la prend. Mode noté « matériau ».

**Rareté** (`rank`) : H commune · F peu commune · D rare · B épique · S légendaire.

**Statistiques** modifiables par l'équipement et les effets : `move_speed`, `max_hp`, `melee_damage`, `armor` (part des dégâts ignorée).

## 2. Les 48 cartes

Chaque section ci-dessous correspond à une valeur de `CardDef.category` (tri des emplacements libres) : §2.1 `combat`, §2.2 `tool`, §2.3 `equipment`, §2.4 `material`, §2.5 `food`, §2.6 `special`.

### 2.1 Action et combat

**Visée.** Toutes les cartes lancées ci-dessous (ciblage AIM) sont en **visée libre** : elles partent vers le point sous le point central du réticule, que le monstre soit sélectionné (Tab) ou non. La sélection ne les détourne jamais ; elle sert à la mêlée, au cadre de cible et aux cartes **autoguidées** (`CardDef.homing` : suivent la cible sélectionnée et la touchent au corps seulement), dont aucune n'existe dans le contenu livré. La fiche Usage du livre dit « Visée libre : vise au réticule » ou « Autoguidé ».

| N° | id | Nom | Mode | Slot | Effet en jeu | Obtention | Rareté | Sert à |
|---|---|---|---|---|---|---|---|---|
| 1 | `caillou` | Caillou | Consommable (pile 99) | — | Lance un caillou vers le point visé au réticule (tir tendu, la pesanteur est compensée : il arrive où l'on vise, à 5 m comme à 30 m) : 6 dégâts, tag `projectile`. Recharge 0,6 s. | Départ ×10. Tas de cailloux (récolte à mains nues, quête cachée `qh_caillou` → ×3). Marché de Blémont : 5 pour 2 J. | H | Œil du cyclope ; recette Rocher |
| 2 | `rocher` | Rocher | Consommable (pile 10) | — | Fait apparaître un rocher 6 m au-dessus du point visé au réticule (le monstre, le sol ; dans le vide, le point à 30 m) ; il tombe au bout de 0,5 s (une cible qui s'éloigne l'évite ; pas de tir ami) : 40 dégâts dans 1,5 m, toujours au corps, tags `projectile`, `heavy`. Recharge 4 s. | Départ ×3. Établi du tailleur (Rocaille) : 5 Cailloux → 1 Rocher. Butin du golem de pierre. | F | Golem (dégâts ×2) |
| 3 | `filet` | Filet | Consommable (pile 10) | — | Lance un filet vers le point visé au réticule, comme un caillou : 0 dégât, tag `net`. Seul moyen de capturer un feu follet (corps de 0,9 m de rayon : se vise sans aide). | Suzon (Port-Goujon) : 4 J. | F | Capture → `feu_follet` |
| 4 | `fronde` | Fronde | Définitive | — | Tire une pierre vers le point visé au réticule, sans rien consommer : 4 dégâts, tag `projectile` (tue le cyclope dans l'œil). Recharge 2 s. | Forge : 1 Peau de loup + 1 Rondelle + 5 J. | D | Remplace le caillou à cadence lente |
| 5 | `torche` | Torche | Durée en main (5 min) | Arme | Brûle cinq minutes **une fois allumée (équipée)** ; rangée, elle s'éteint et garde le temps qu'il lui reste ; à 0 elle disparaît. Mêlée 8 dégâts, tags `weapon`, `fire`. Les monstres-arbres subissent ×3 du feu (mais ne donnent pas de rondelles). | Taverniers : 3 J. Récompense de `q_courrier` (×2). | H | Combat contre les monstres-arbres |
| 46 | `boule_de_feu` | Boule de feu | Consommable (pile 10) | — | Projectile vers le point visé au réticule : 18 dégâts, tags `projectile`, `fire`. À l'impact, explosion de 2 m de rayon : 8 dégâts aux autres monstres, toujours au corps. Recharge 3 s. Monstre-arbre : ×3 (feu). | **Fusion de 3 cartes** au cercle de pierres : 1 Feu follet + 1 Torche + 1 Champignon lunaire → **3** Boules de feu. | D | Dégâts de zone ; meutes de loups, monstres-arbres |

### 2.2 Outils (définitifs)

| N° | id | Nom | Mode | Slot | Effet en jeu | Obtention | Rareté | Sert à |
|---|---|---|---|---|---|---|---|---|
| 6 | `hache` | Hache | Définitive | Arme | Mêlée 12 dégâts, tags `weapon`, `axe`, `tool`. | Marché de Blémont : 30 J. | F | Coupe du bois (`buche`, arbres à couper de Blémont et du Bois central) ; butin `rondelle_monstre_arbre` |
| 7 | `faux` | Faux | Définitive | Arme | Mêlée 6 dégâts, tags `weapon`, `scythe`, `tool`. | Marché de Blémont : 15 J. | H | Récolte `herbe_medicinale` |
| 8 | `canne_a_peche` | Canne à pêche | Définitive | Arme | Mêlée 2 dégâts, tags `fishing_rod`, `tool`. | Donnée par Marius au début de `q_goujons`. | H | Pêche `goujon` |
| 9 | `canne_a_peche_v2` | Canne à pêche v2 | Définitive | Arme | Mêlée 3 dégâts, tags `fishing_rod`, `fishing_rod_v2`, `tool`. | Récompense de `q_goujons` (pêcher 5 goujons). | D | Pêche `carpe_doree` |
| 10 | `pioche` | Pioche | Définitive | Arme | Mêlée 10 dégâts, tags `weapon`, `pickaxe`, `tool`. Golem : ×3. | Forge de Rocaille : 40 J. | F | Récolte `minerai_de_fer` ; butin `coeur_de_golem` |
| 11 | `meule` | Meule à main | Définitive | — | Aucun usage direct, tag `grinder`. Doit être dans le livre pour moudre. | Récompense de `q_meule` (apporter 3 Blés à Lucette). | F | Recette `farine_de_ble` |

### 2.3 Équipement (les 7 emplacements)

| N° | id | Nom | Mode | Slot | Effet en jeu | Obtention | Rareté | Sert à |
|---|---|---|---|---|---|---|---|---|
| 12 | `epee_de_fer` | Épée de fer | Définitive | Arme | Mêlée 22 dégâts, tags `weapon`, `sword`. | Forge : 2 Lingots + 1 Rondelle + 10 J. | D | Meilleure arme de mêlée |
| 13 | `chapeau_de_paille` | Chapeau de paille | Définitive | Tête | `max_hp` +10. | Marché de Blémont : 12 J. | H | — |
| 14 | `casque_de_fer` | Casque de fer | Définitive | Tête | `armor` +0,10. | Forge : 2 Lingots + 1 Peau de loup. | D | — |
| 15 | `tunique_de_cuir` | Tunique de cuir | Définitive | Torse | `armor` +0,15. | Forge : 3 Peaux de loup + 5 J. | F | — |
| 16 | `amulette_de_hate` | Amulette de hâte | Durée portée (5 min, figée une fois rangée) | Amulette | `move_speed` +2 m/s. | Le Furet (contrebandier) : 20 J. | D | Voyager vite entre deux villes |
| 17 | `amulette_du_cyclope` | Amulette du cyclope | Définitive | Amulette | `move_speed` +1 m/s, `max_hp` +30. | **Fusion de 3 cartes** à l'autel de fusion, **de nuit** : Œil de cyclope + Feu follet + Cœur de golem. | S | Carte ultime du concept |
| 18 | `bottes_de_marche` | Bottes de marche | Définitive | Bottes | `move_speed` +1 m/s. | Récompense de `q_loups` (tuer 3 loups pour Rolan). | F | — |
| 19 | `ceinture_de_contrebandier` | Ceinture de contrebandier | Définitive | Ceinture | `max_hp` +20. | **Contextuelle** : utiliser la Carte au trésor au Vieux Chêne (`qh_tresor`). | B | — |
| 20 | `gants_de_bucheron` | Gants de bûcheron | Définitive | Gants | `melee_damage` +5. | Forge : 2 Peaux de loup + 2 Rondelles. | F | — |

### 2.4 Matériaux

| N° | id | Nom | Mode | Effet en jeu | Obtention | Rareté | Sert à |
|---|---|---|---|---|---|---|---|
| 21 | `ble` | Blé | Matériau (pile 99) | — | Champs de Blémont, à mains nues (`qh_ble`). | H | Farine ; `q_meule` ; vente 1 J |
| 22 | `farine_de_ble` | Farine de blé | Matériau (pile 99) | — | Établi du boulanger : 2 Blés, outil `grinder`. | H | Pain ; Tarte du pêcheur |
| 23 | `goujon` | Goujon | Matériau (pile 99) | — | Points de pêche du lac, canne équipée (`qh_goujon`). | H | Goujon grillé ; Tarte ; vente 3 J |
| 24 | `carpe_doree` | Carpe dorée | Matériau (pile 20) | — | Eaux profondes au bout du ponton, **Canne v2** équipée (`qh_carpe`). | D | Festin royal ; Carte au trésor ; vente 25 J |
| 25 | `rondelle_monstre_arbre` | Rondelle de monstre-arbre | Matériau (pile 99) | — | Tuer un monstre-arbre **avec la hache** (butin conditionnel). | F | Lingot, Épée, Gants, Fronde ; vente 4 J |
| 26 | `peau_de_loup` | Peau de loup | Matériau (pile 99) | — | Butin du loup (60 %). | H | Tunique, Casque, Gants, Fronde ; vente 4 J |
| 27 | `minerai_de_fer` | Minerai de fer | Matériau (pile 99) | — | Filons de la carrière de Rocaille, pioche équipée (`qh_minerai`). | F | Lingot |
| 28 | `lingot_de_fer` | Lingot de fer | Matériau (pile 99) | — | Forge : 2 Minerais + 1 Rondelle (combustible). | F | Épée, Casque ; vente 12 J |
| 29 | `herbe_medicinale` | Herbe médicinale | Matériau (pile 99) | — | Hautes herbes (prairie, lisière), **faux équipée** (`qh_herbe`). | H | Tisane, Tarte, Philtre ; vente 2 J |
| 30 | `champignon_lunaire` | Champignon lunaire | Matériau (pile 20) | — | Sous-bois, **de nuit seulement**, à mains nues (`qh_champignon`). | D | Philtre lunaire |
| 31 | `oeil_de_cyclope` | Œil de cyclope | Matériau (pile 5) | — | Butin du cyclope (tuable seulement par un projectile dans l'œil). | B | Amulette du cyclope |
| 32 | `feu_follet` | Feu follet | Matériau (pile 5) | — | **Contextuelle** : toucher un feu follet avec un Filet. Ils n'apparaissent que **la nuit, dans les cimetières**. | B | Amulette du cyclope |
| 33 | `coeur_de_golem` | Cœur de golem | Matériau (pile 5) | — | Golem de pierre achevé **à la pioche** (butin conditionnel). | B | Amulette du cyclope |
| 47 | `pince_de_crabe` | Pince de crabe | Matériau (pile 99) | — | Butin du crabe des grèves (70 %), Anse aux Crabes. Ajoutée en T21 comme exemple du guide de contenu. | H | `q_pinces` ; vente 2 J |
| 48 | `buche` | Bûche | Matériau (pile 99) | — | Arbres à couper (lisière de Blémont, Bois central), **hache équipée** (`qh_buche`, récolte de 2 s). | H | Vente 2 J (Basile) |

### 2.5 Nourriture et potions (consommables)

| N° | id | Nom | Mode | Effet en jeu | Obtention | Rareté | Sert à |
|---|---|---|---|---|---|---|---|
| 34 | `pain` | Pain | Consommable (pile 20) | Soigne 25 PV. | Établi du boulanger : 2 Farines. | H | Festin royal ; vente 6 J |
| 35 | `goujon_grille` | Goujon grillé | Consommable (pile 20) | Soigne 15 PV. | Cuisine de Port-Goujon : 1 Goujon. | H | Vente 5 J |
| 36 | `tisane_d_herbes` | Tisane d'herbes | Consommable (pile 20) | Soigne 40 PV. | Cuisine : 2 Herbes médicinales. | H | — |
| 37 | `tarte_du_pecheur` | Tarte du pêcheur | Consommable (pile 10) | Soigne 60 PV. | Cuisine : 1 Farine + 2 Goujons + 1 Herbe. | F | Festin royal |
| 38 | `philtre_lunaire` | Philtre lunaire | Consommable (pile 10) | `melee_damage` +10 pendant 3 min. | Cuisine : 1 Champignon lunaire + 2 Herbes. | D | — |
| 39 | `festin_royal` | Festin royal | Consommable (pile 5) | Soigne tout et donne `max_hp` +50 pendant 10 min. | **Fusion de 3 cartes** à la cuisine : Pain + Tarte du pêcheur + Carpe dorée. | B | — |

### 2.6 Spéciales

| N° | id | Nom | Mode | Effet en jeu | Obtention | Rareté | Sert à |
|---|---|---|---|---|---|---|---|
| 40 | `chope_du_voyageur` | Chope du voyageur | Définitive | Soigne 8 PV. Recharge 30 s. | **Quête cachée** `qh_chope` : avoir parlé aux trois taverniers. | D | Petit soin permanent |
| 41 | `parchemin_de_retour` | Parchemin de retour | Consommable (pile 5) | Ramène à la dernière taverne où l'on s'est reposé. Refusé (non consommé) si aucune. | Taverniers : 10 J. | F | Raccourci de voyage |
| 42 | `panier_de_l_hotel` | Panier de l'hôtel | Durée (20 min) | Soigne 30 PV. Recharge 60 s, usages illimités tant que le panier n'est pas périmé. | Honorine (hôtel de Blémont) : 15 J. | F | Soin d'expédition |
| 43 | `carte_au_tresor` | Carte au trésor | Consommable | **Utilisable seulement au Vieux Chêne.** Y révèle le trésor du Furet. | Le Furet : troc contre 1 Carpe dorée. | D | → Ceinture de contrebandier + 60 J |
| 44 | `lettre_scellee` | Lettre scellée | Matériau | — | Remise par Gaspard au début de `q_courrier`. | H | À remettre à Orso (Rocaille) |
| 45 | `jenny` | Jenny | Matériau (pile 9999) | Monnaie. | Voir §4. | H | Voir §4 |

### 2.7 Cartes numérotées (les 20 pages du livre)

Sont numérotées les cartes qui se **gagnent** : artisanat avancé, quête, combat à règle spéciale, déclencheur contextuel, fusion. Restent libres (`number = -1`, 28 cartes) : la Boule de feu, le Jenny, la Lettre scellée (objet de quête), les trois cartes à durée (elles expirent), les cartes de départ, les outils et consommables achetés en boutique, les matériaux et la nourriture de base.

| Page | id | Voie d'obtention | Se perd si… (dernier exemplaire) |
|---|---|---|---|
| 000 | `meule` | Quête `q_meule` | jamais (définitive) |
| 001 | `canne_a_peche_v2` | Quête `q_goujons` | jamais |
| 002 | `tarte_du_pecheur` | Cuisine | mangée, ou fusionnée en Festin |
| 003 | `bottes_de_marche` | Quête `q_loups` | jamais |
| 004 | `tunique_de_cuir` | Forge | jamais |
| 005 | `gants_de_bucheron` | Forge | jamais |
| 006 | `fronde` | Forge | jamais |
| 007 | `casque_de_fer` | Forge | jamais |
| 008 | `epee_de_fer` | Forge | jamais |
| 009 | `carpe_doree` | Pêche à la Canne v2 | vendue, troquée, ou fusionnée en Festin |
| 010 | `champignon_lunaire` | Récolte de nuit | cuisiné en Philtre |
| 011 | `philtre_lunaire` | Cuisine | bu |
| 012 | `chope_du_voyageur` | Quête cachée `qh_chope` | jamais |
| 013 | `carte_au_tresor` | Troc du Furet | utilisée au Vieux Chêne |
| 014 | `ceinture_de_contrebandier` | Carte au trésor au Vieux Chêne | jamais |
| 015 | `festin_royal` | Fusion de 3 cartes | mangé |
| 016 | `oeil_de_cyclope` | Cyclope, projectile dans l'œil | fusionné en Amulette |
| 017 | `coeur_de_golem` | Golem achevé à la pioche | fusionné en Amulette |
| 018 | `feu_follet` | Filet, de nuit, au cimetière | fusionné en Amulette |
| 019 | `amulette_du_cyclope` | Fusion de 3 cartes, de nuit | jamais |

Règles du livre (ARCHI §9.3) : le premier exemplaire d'une carte numérotée se range seul dans sa page, qui lui est réservée ; les doublons vont dans les emplacements libres ; recettes et usages prennent d'abord les doublons, la page en dernier ; une page vidée fait reculer la progression.

Fabriquer des Boules de feu consomme un Feu follet et un Champignon lunaire : la fusion prend les doublons d'abord, et l'interface prévient si elle doit vider une page.

Ce que cela exige du joueur pour finir : détenir les 20 cartes **en même temps**. Les ingrédients consommés doivent donc être obtenus en double — 3 Carpes dorées (une gardée, une pour le Festin, une troquée contre la première Carte au trésor) plus une quatrième pour la seconde Carte au trésor à garder, 2 Tartes, 2 Champignons, 2 Yeux, 2 Cœurs, 2 Feux follets. Toutes ces sources sont répétables (pêche, récolte, réapparition des monstres, troc).

Répartition : 6 action et combat · 6 outils · 9 équipements (7 emplacements couverts, arme et tête et amulette en double) · 15 matériaux · 6 nourritures et potions · 6 spéciales.
Par mode : 12 consommables · 3 à durée · 16 définitives · 17 matériaux.

## 3. Graphe d'obtention

### 3.1 Chaînes d'artisanat

```
Départ : caillou ×10, rocher ×3, jenny ×20

Champs (mains nues) ─► ble ─┬─ ×3 à Lucette ─► meule
                            └─ ×2 + [meule] @établi du boulanger ─► farine_de_ble ─┬─ ×2 @établi ─► pain ──────────┐
                                                                                   │                               │
Marius ─► canne_a_peche ─► goujon ─┬─ @cuisine ─► goujon_grille                    │                               │
                                   ├─ ×5 pêchés ─► canne_a_peche_v2 ─► carpe_doree ┼───────────────────────────────┤
                                   └─ ×2 ─┐                                        │                               │
faux (marché) ─► herbe_medicinale ─┬─ ×1 ─┴─ + farine @cuisine ─► tarte_du_pecheur ┴───────────────────────────────┤
                                   ├─ ×2 @cuisine ─► tisane_d_herbes                                               │
                                   └─ ×2 + champignon_lunaire (nuit) @cuisine ─► philtre_lunaire                   │
                                                                                                                   ▼
                                             FUSION @cuisine : pain + tarte_du_pecheur + carpe_doree ─► festin_royal

hache (marché) ─┬─ arbres à couper (Blémont, Bois central) ─► buche ─► vente 2 J (Basile)
                └─ monstre-arbre tué à la hache ─► rondelle_monstre_arbre ─┐
loup ─► peau_de_loup ───────────────────────────────────────────────────┐ │
pioche (forge) ─► minerai_de_fer ─ ×2 + rondelle @forge ─► lingot_de_fer │ │
                                                             │           │ │
      @forge : 2 lingots + 1 rondelle + 10 J ─► epee_de_fer ◄┤           │ │
      @forge : 2 lingots + 1 peau ─► casque_de_fer ◄─────────┘◄──────────┤ │
      @forge : 3 peaux + 5 J ─► tunique_de_cuir ◄────────────────────────┤ │
      @forge : 2 peaux + 2 rondelles ─► gants_de_bucheron ◄──────────────┤◄┤
      @forge : 1 peau + 1 rondelle + 5 J ─► fronde ◄─────────────────────┘◄┘

Tas de cailloux (mains nues) ─► caillou ─ ×5 @établi du tailleur ─► rocher

FUSION @autel de fusion : feu_follet + torche (taverne) + champignon_lunaire ─► boule_de_feu ×3
```

### 3.2 Chaîne de la carte ultime

```
caillou ou fronde ─► projectile dans l'ŒIL du cyclope ────────────► oeil_de_cyclope ─┐
filet (Suzon) ─► feu follet, de NUIT, dans un CIMETIÈRE ───────────► feu_follet ─────┤
pioche ─► golem de pierre ACHEVÉ À LA PIOCHE ──────────────────────► coeur_de_golem ─┤
                                                                                      ▼
                          FUSION @autel de fusion (Cercle de pierres), de NUIT ─► amulette_du_cyclope
```

### 3.3 Déclencheurs contextuels

| Carte obtenue | Condition complète | Mécanisme (sans code spécifique) |
|---|---|---|
| `rondelle_monstre_arbre` | Coup fatal porté avec la hache | `LootRule.required_tags = [axe]` |
| `oeil_de_cyclope` | Projectile direct dans la zone `eye` (réticule sur l'œil ; « Dans l'œil ! ») | `DamageRule` (seule faille) + butin |
| `coeur_de_golem` | Coup fatal porté à la pioche | `LootRule.required_tags = [pickaxe]` |
| `feu_follet` | Filet, sur un feu follet, de nuit, dans un cimetière | Monstre invulnérable sauf tag `net` ; `MonsterSpawner.only_night` posé dans les cimetières ; butin `required_tags = [net]` |
| `champignon_lunaire` | Récolte de nuit | `GatherNode.conditions = [ContextCondition(nuit)]` |
| `carpe_doree` | Canne v2 équipée | `GatherNode.required_tool_tag = fishing_rod_v2` |
| `herbe_medicinale` | Faux équipée | `GatherNode.required_tool_tag = scythe` |
| `buche` | Hache équipée | `GatherNode.required_tool_tag = axe` |
| `ceinture_de_contrebandier` | Carte au trésor utilisée au Vieux Chêne | `CardDef.use_conditions = [ContextCondition(area = vieux_chene)]` + quête cachée sur `card_used` |
| `amulette_du_cyclope` | Trois trophées, à l'autel, de nuit | `RecipeDef` masquée + `ContextCondition(nuit)` |
| `festin_royal` | Trois plats précis | `RecipeDef` masquée (n'apparaît que si l'on possède les trois) |
| `boule_de_feu` | Trois cartes précises, à l'autel (de jour comme de nuit) | `RecipeDef` masquée, sortie ×3 |
| `chope_du_voyageur` | Avoir parlé aux 3 taverniers | Quête cachée à 3 objectifs `npc_talked` |

### 3.4 Quêtes

| id | Type | Donnée par | Objectif | Récompense |
|---|---|---|---|---|
| `qh_ble` | cachée, répétable | — | `gathered {kind: wheat}` | Blé ×1 |
| `qh_caillou` | cachée, répétable | — | `gathered {kind: pebbles}` | Caillou ×3 |
| `qh_goujon` | cachée, répétable | — | `gathered {kind: goujon}` | Goujon ×1 |
| `qh_carpe` | cachée, répétable | — | `gathered {kind: carpe_doree}` | Carpe dorée ×1 |
| `qh_herbe` | cachée, répétable | — | `gathered {kind: tall_grass}` | Herbe médicinale ×1 |
| `qh_minerai` | cachée, répétable | — | `gathered {kind: iron_vein}` | Minerai de fer ×1 |
| `qh_champignon` | cachée, répétable | — | `gathered {kind: moon_mushroom}` | Champignon lunaire ×1 |
| `qh_buche` | cachée, répétable | — | `gathered {kind: wood}` | Bûche ×1 |
| `qh_tresor` | cachée, unique | — | `card_used {card_id: carte_au_tresor, area: vieux_chene}` | Ceinture de contrebandier + 60 J |
| `qh_chope` | cachée, unique | — | `npc_talked` × gaspard, maelle, orso | Chope du voyageur |
| `q_meule` | PNJ | Lucette | Remettre 3 Blés (`delivered`) | Meule à main |
| `q_goujons` | PNJ | Marius (donne la Canne) | `gathered {kind: goujon}` ×5 | Canne à pêche v2 |
| `q_loups` | PNJ | Rolan | `monster_killed {monster_id: loup}` ×3 | Bottes de marche + 15 J |
| `q_courrier` | PNJ | Gaspard (donne la Lettre) | Remettre la Lettre à Orso (`delivered`) | 40 J + Torche ×2 |
| `q_cyclope` | PNJ | Ysée | `monster_killed {monster_id: cyclope}` | 80 J |
| `q_pantin` | PNJ (tutoriel) | Anselme | `monster_hit {monster_id: pantin}` ×3 (tout coup compte, même à 0 dégât) | 10 J |
| `q_pinces` | PNJ | Noé | Remettre 3 Pinces de crabe (`delivered`) | 12 J |

La Carte au trésor ne peut être utilisée qu'une fois avec profit : sa condition d'usage inclut « `qh_tresor` pas encore terminée ».

## 4. Économie du Jenny

Le Jenny est une **carte** empilable (`jenny`, pile de 9999) : il occupe **une seule place** sur les 45 emplacements libres, quel que soit le montant. Un prix est l'entrée d'une recette de magasin, une vente est une recette inverse, une récompense est un `GiveCardAction`. Aucun système monétaire séparé.

**Sources**

| Source | Montant |
|---|---|
| Départ | 20 J |
| Butin de monstre | Loup 2–4 · Crabe 1–3 · Monstre-arbre 3–6 · Golem 8–12 · Cyclope 50 · Feu follet 0 |
| Vente de cartes aux vendeurs | Blé 1 · Herbe 2 · Bûche 2 · Pince de crabe 2 · Goujon 3 · Rondelle 4 · Peau 4 · Goujon grillé 5 · Pain 6 · Lingot 12 · Carpe dorée 25 |
| Récompenses de quêtes | `q_pantin` 10 · `q_pinces` 12 · `q_loups` 15 · `q_courrier` 40 · `q_cyclope` 80 · `qh_tresor` 60 |

**Dépenses**

| Dépense | Prix |
|---|---|
| Outils et équipement au marché | Faux 15 · Hache 30 · Chapeau 12 · Cailloux ×5 : 2 |
| Forge | Pioche 40 ; frais de forge dans certaines recettes (5 à 10 J) |
| Taverne | **Repos 5 J** (soin complet + point de réapparition) · Torche 3 · Parchemin de retour 10 |
| Hôtel | Panier de l'hôtel 15 |
| Port-Goujon | Filet 4 |
| Contrebandier | Amulette de hâte 20 |

Chaque vendeur n'achète que ce qui le concerne (Basile : produits des champs et de la forêt ; Suzon : poisson ; Brunhilde : métal, peaux, rondelles). Les prix de vente sont toujours inférieurs au coût de fabrication en Jenny : aucune boucle d'enrichissement infini sans récolte ni combat.

Amorçage vérifié : avec 20 J de départ, le joueur achète la Faux (15 J) ; le blé se ramasse à mains nues et se vend ; la Hache (30 J) est atteignable par la vente de blé, de pain et d'herbes ou par le butin des loups (scénario `tests/e2e/test_l_economie.gd`).

Cas du joueur qui met tout dans la Hache (20 J de départ + 10 J de `q_pantin` = 30 J) : la hache coupe les 4 arbres de la lisière de Blémont (4 bûches, 8 J) et achève un monstre-arbre du Bois central (rondelle 4 J + 3 à 6 J de butin), soit 15 à 18 J : la Faux est payée. Le blé reste vendable à mains nues. Vérifié par le même scénario, sur les vrais PNJ et les vrais points de bois de Blémont. Les dialogues d'Anselme (« Comment gagner des Jenny ? », fin du tutoriel) et de Basile (« Comment me remplir la bourse ? », outils, monstres-arbres) l'indiquent au joueur.

## 5. Contenu du monde exigé par ces cartes

### 5.1 Lieux

| Lieu | Contient |
|---|---|
| **Blémont** (ville) | Point d'apparition ; tutoriel à côté (Anselme, pantin d'entraînement) ; taverne (Gaspard), hôtel (Honorine), marché (Basile), boulangerie avec établi `baker_bench` (Lucette), **cimetière** `cimetiere_blemont` (Firmin, feux follets la nuit), champs de blé, hautes herbes et 4 arbres à couper (`wood`) en lisière ouest |
| **Port-Goujon** (ville) | Taverne (Maëlle), cuisine `kitchen` (Suzon), ponton avec points de pêche `goujon`, eaux profondes `carpe_doree`, **cimetière** `cimetiere_port_goujon`, tas de cailloux sur la berge, Marius |
| **Rocaille** (ville) | Taverne (Orso), forge `forge` (Brunhilde), établi du tailleur `stonecutter`, **cimetière** `cimetiere_rocaille`, Ysée |
| Carrière de Rocaille | Filons `iron_vein`, tas de cailloux, golems de pierre |
| Antre du cyclope (près de Rocaille) | 1 cyclope, terrain dégagé |
| Planque du Furet (à l'écart de Rocaille) | Le Furet |
| Bois central | Monstres-arbres, loups, champignons lunaires, hautes herbes, 6 arbres à couper (`wood`) |
| Cercle de pierres (bois) | Autel de fusion `fusion_altar` |
| Vieux Chêne (bois) | Zone `vieux_chene` |
| Camp de l'Ouest (route Blémont–Rocaille) | Rolan, loups aux alentours |
| Camp de l'Est (route Port-Goujon–Rocaille) | Perrine, tas de cailloux |
| Anse aux Crabes (biome `lande`, au sud, au bord de la mer ; route depuis la route Blémont–Port-Goujon) | Noé et sa cabane, 3 crabes des grèves |

Chaque ville a une taverne et un cimetière : ce sont les deux points de réapparition (ARCHI §8.2).

### 5.2 PNJ (16, les 6 rôles couverts)

| id | Nom | Rôle | Lieu | Fonction |
|---|---|---|---|---|
| `gaspard` | Gaspard | tavernier | Blémont | Repos, magasin `shop_taverne`, donne `q_courrier` |
| `maelle` | Maëlle | tavernier | Port-Goujon | Repos, magasin `shop_taverne` |
| `orso` | Orso | tavernier | Rocaille | Repos, magasin `shop_taverne`, reçoit la Lettre |
| `honorine` | Honorine | tavernier (hôtelière) | Blémont | Magasin `shop_hotel` |
| `basile` | Basile | vendeur | Blémont | Magasin `shop_marche` (vente et rachat) |
| `brunhilde` | Brunhilde | vendeur (forgeronne) | Rocaille | Magasin `shop_forge` ; indique la forge |
| `suzon` | Suzon | cuisinier | Port-Goujon | Magasin `shop_port` ; indices sur le Festin |
| `lucette` | Lucette | villageois (boulangère) | Blémont | `q_meule` |
| `marius` | Marius | villageois (pêcheur) | Port-Goujon | `q_goujons`, donne la Canne ; indice sur la carpe |
| `firmin` | Firmin | villageois (fossoyeur) | Blémont | Indices sur les feux follets et le filet |
| `perrine` | Perrine | villageois | Camp de l'Est | Indices sur le Cercle de pierres et la nuit |
| `rolan` | Rolan | aventurier | Camp de l'Ouest | `q_loups` |
| `ysee` | Ysée | aventurier | Rocaille | `q_cyclope` ; indices sur l'œil et le golem |
| `le_furet` | Le Furet | contrebandier | Planque | Magasin `shop_contrebandier` (Amulette de hâte, Carte au trésor) |
| `anselme` | Anselme | aventurier (tuteur) | Blémont, près du point d'apparition | Explique le but, le livre, les cartes, le combat et la mort ; donne `q_pantin` |
| `noe` | Noé | villageois (ramasseur d'épaves) | Anse aux Crabes | `q_pinces` |

### 5.3 Monstres (6, plus le pantin d'entraînement)

| id | Lieu | Règles | Butin |
|---|---|---|---|
| `monstre_arbre` | Bois central | Feu ×3 | Rondelle (si tag `axe`), 3–6 J |
| `cyclope` | Antre | Invulnérable ; projectile direct dans `eye` (réticule sur l'œil, sélectionné ou non) → mort | Œil de cyclope, 50 J |
| `loup` | Bois, abords des routes | Aucune ; **meute** (`pack_radius` 12 m) | Peau de loup (60 %), 2–4 J |
| `crabe` | Anse aux Crabes | Aucune ; errant (ne riposte que si on le frappe) | Pince de crabe (70 %), 1–3 J |
| `golem_de_pierre` | Carrière | Dégâts ×0,2 par défaut ; `pickaxe` ×3 ; `heavy` ×2 | Rocher ×1, 8–12 J, Cœur de golem (si tag `pickaxe`) |
| `feu_follet` | Cimetières, **nuit seulement** | Invulnérable ; tag `net` → capturé | Feu follet (si tag `net`) |
| `pantin` | Blémont (tutoriel), point fixe | Ne frappe pas, ne bouge pas, **ne meurt pas** (plancher `min_hp`), PV rendus 5 s après le dernier coup | Aucun |

### 5.4 Points de récolte (`GatherNode.kind`)

| kind | Outil équipé | Condition | Lieu | Réapparition |
|---|---|---|---|---|
| `wheat` | — | — | Champs de Blémont | 60 s |
| `pebbles` | — | — | Carrière, berge du lac, Camp de l'Est | 45 s |
| `tall_grass` | `scythe` | — | Lisières, prairie | 60 s |
| `goujon` | `fishing_rod` | — | Ponton (durée 4 s) | inépuisable |
| `carpe_doree` | `fishing_rod_v2` | — | Bout du ponton (durée 8 s) | 120 s |
| `iron_vein` | `pickaxe` | — | Carrière (durée 3 s) | 120 s |
| `moon_mushroom` | — | nuit | Bois central | 180 s |
| `wood` | `axe` | — | Lisière ouest de Blémont (4), Bois central (6) ; invite « Couper du bois » (durée 2 s). L'arbre disparaît, sa souche reste | 120 s |

### 5.5 Stations et magasins (`RecipeDef.station`)

| station | Lieu | Recettes |
|---|---|---|
| `baker_bench` | Boulangerie de Blémont | Farine, Pain |
| `kitchen` | Cuisine de Port-Goujon | Goujon grillé, Tisane, Tarte, Philtre, **Festin royal (masquée)** |
| `forge` | Rocaille | Lingot, Épée, Casque, Tunique, Gants, Fronde |
| `stonecutter` | Rocaille | Rocher |
| `fusion_altar` | Cercle de pierres | **Amulette du cyclope (masquée, nuit)**, **Boule de feu ×3 (masquée)** |
| `shop_marche` | Basile | Achat : Faux, Hache, Chapeau, Cailloux ×5. Rachat : Blé, Herbe, Bûche, Pain, Rondelle, Peau |
| `shop_forge` | Brunhilde | Achat : Pioche. Rachat : Lingot, Peau, Rondelle |
| `shop_port` | Suzon | Achat : Filet. Rachat : Goujon, Goujon grillé, Carpe dorée, Pince de crabe |
| `shop_taverne` | Les 3 taverniers | Torche, Parchemin de retour |
| `shop_hotel` | Honorine | Panier de l'hôtel |
| `shop_contrebandier` | Le Furet | Amulette de hâte (20 J), Carte au trésor (1 Carpe dorée) |

## 6. Vérification

- **Aucune carte orpheline** : chacune des 48 a au moins une source (colonne « Obtention ») présente au §5, et un usage (effet direct, emplacement d'équipement, ingrédient, monnaie ou objet de quête).
- **Aucune dépendance circulaire** : les racines sont les cartes de départ, les récoltes à mains nues (`wheat`, `pebbles`, `moon_mushroom`), les dons de PNJ (Canne, Lettre) et les achats. Ordre possible : Blé → Meule → Farine → Pain ; Faux → Herbe ; Canne → Goujon → Canne v2 → Carpe ; Hache → Bûche, Rondelle ; Pioche → Minerai → Lingot (+ Rondelle) → Épée, Casque ; Loup → Peau → Tunique, Gants, Fronde ; trois trophées → Amulette du cyclope. Aucune carte n'exige, directement ou non, une carte qui l'exige.
- **Jenny amorçable** sans combat (vente de blé) et sans achat préalable ; et même après avoir tout dépensé dans la Hache (bûches, monstre-arbre, voir §4).
- **Tout tient dans le premier biome** : 3 villes, 2 camps, bois, carrière, lac, antre, cercle de pierres. Seule exception : l'Anse aux Crabes (T21), dans le biome `lande` ajouté au sud pour valider le guide de contenu.
- **Boule de feu** : ses trois ingrédients existent déjà (Feu follet : filet, nuit, cimetière ; Torche : taverniers ; Champignon lunaire : récolte de nuit) et l'autel de fusion aussi ; aucun cycle (elle n'entre dans aucune recette). Son explosion frappe toujours la zone `body` : elle ne peut pas tuer le cyclope, dont la seule faille est un projectile direct dans l'œil (une boule de feu lancée droit dans l'œil le tue, comme un caillou ; son souffle, jamais).
- **Butin à plusieurs** : chaque joueur ayant infligé au moins 20 % des dégâts a son propre tirage ; les butins conditionnés (Rondelle à la hache, Cœur à la pioche, Œil, Feu follet) ne vont qu'à celui qui porte le coup fatal (ARCHI §14.2).
- **Aucune carte numérotée orpheline ni bloquante** : les 20 ont une source répétable ou sont définitives ; aucune n'est à durée ; aucune n'est unique au point d'être consommée sans pouvoir être refaite (la seconde Carte au trésor reste dans le livre : elle ne peut plus être utilisée une fois le trésor trouvé, mais le Furet la troque toujours). Les ingrédients d'une carte numérotée qui sont eux-mêmes numérotés (Tarte, Carpe, Champignon, Œil, Cœur, Feu follet) sont tous refaisables.
- **Le livre est finissable avec 45 emplacements libres** : 28 cartes libres au plus, dont beaucoup ne servent qu'en passant.
- **Choix d'équilibrage à confirmer en jeu** : tous les nombres (dégâts, prix, durées, taux) sont des valeurs de départ, modifiables dans les `.tres` sans toucher au code.
