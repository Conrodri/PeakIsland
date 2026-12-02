# PeakIsland — Recette finale à deux joueurs (T21)

Cette liste sert à valider le squelette en vrai, à deux. Chaque ligne indique comment elle est vérifiée :

- **AUTO** : un test le vérifie à chaque `verify.ps1`. La source est donnée entre parenthèses : `mp_test` (deux instances réelles, hôte et client), un scénario `e2e` (session solo, vrais systèmes et vrai contenu), ou un test unitaire.
- **CAPTURE** : constaté sur une capture du vrai jeu en solo, prise pendant T21 (outil temporaire, non versionné).
- **À LA MAIN** : seul un humain peut le juger (ressenti, lisibilité, réseau réel). C'est la partie à jouer.

Dernier passage automatique (T21) : `verify.ps1` tout vert. Il comprend 756 tests unitaires et de scénario, `mp_test` 41/41, et le bilan e2e « 47 / 47 cartes obtenues par leur voie ».

## 0. Préparation

1. Deux postes sur le même réseau, ou deux fenêtres sur un même poste.
   - Sur un même poste, lancez la seconde instance avec un autre profil : `-- --profile=joueur2`. Sinon les deux fenêtres partagent le même jeton de joueur.
2. **Hôte** : bouton *Héberger* (port 24565 par défaut ; ouvrir le port UDP dans le pare-feu si deux postes).
3. **Client** : saisir l'adresse de l'hôte, puis *Rejoindre*.
4. Pour repartir de zéro, videz les sauvegardes de **l'hôte** : dossier `user://saves/default` (`%APPDATA%\Godot\app_userdata\PeakIsland\saves\default` sous Windows). C'est le serveur qui sauvegarde tous les joueurs.

## 1. Connexion hôte et client

| # | Vérification | Comment |
|---|---|---|
| 1.1 | Le client se connecte et voit son joueur et celui de l'hôte | AUTO (`mp_test` : « connexion du client », « apparition croisée ») |
| 1.2 | Le mouvement et les animations (marche, course, saut, attaque) de chacun sont vus par l'autre | AUTO (`mp_test` : « le client a marché », anim_state répliqués dans les deux sens) |
| 1.3 | Une téléportation serveur est répliquée | AUTO (`mp_test`) |
| 1.4 | Le départ du client est vu par l'hôte ; journaux sans erreur des deux côtés | AUTO (`mp_test`) |
| 1.5 | Connexion entre **deux postes réels** (pare-feu, latence) ; le mouvement de l'autre est fluide, sans saccades ni glissades | **À LA MAIN** |
| 1.6 | Nom du joueur affiché au-dessus de l'autre ; refus propre si l'adresse est fausse (message, retour au menu) | **À LA MAIN** |

## 2. Tutoriel (Blémont)

| # | Vérification | Comment |
|---|---|---|
| 2.1 | Apparition à Blémont, à côté du coin d'entraînement (Anselme, pantin, panneau « Entraînement ») | CAPTURE (`00_apparition_blemont_tutoriel.png`) ; AUTO (`tests/sites/test_blemont_tutorial.gd`) |
| 2.2 | Dotation de départ : Caillou ×10, Rocher ×3, Jenny ×20 ; livre fermé ; PV pleins | AUTO (`e2e` a : nouveau joueur) |
| 2.3 | Anselme donne `q_pantin` ; 3 coups au pantin la terminent ; le pantin ne meurt pas et se soigne | AUTO (`tests/monsters/test_monster_pantin.gd`, `test_story_data.gd`) |
| 2.4 | Les répliques d'Anselme se lisent bien, les touches citées sont les bonnes, un débutant comprend quoi faire | **À LA MAIN** (les deux joueurs) |
| 2.5 | Les deux joueurs frappent le pantin en même temps sans gêne | **À LA MAIN** |

## 3. Livre et cartes

| # | Vérification | Comment |
|---|---|---|
| 3.1 | Ouvrir le livre (clic droit / `book_toggle`) ; l'ouverture est validée par le serveur et répliquée | AUTO (`mp_test` : « livre du client ouvert ») |
| 3.2 | Une carte lancée livre ouvert est validée par le serveur (caillou sur un monstre) ; usage livre fermé, carte non possédée ou hors de portée refusés, rien n'est consommé | AUTO (`mp_test` : demandes falsifiées ; `e2e` f : refus) |
| 3.3 | Équiper une arme (hache) ; l'arme tenue est visible chez l'autre joueur | AUTO (`mp_test` ; `e2e` e : hache) |
| 3.4 | Barre rapide (1–9, molette) et ciblage (Tab, clic : cadre de cible, mêlée verrouillée ; ne détourne pas les cartes en visée libre) | AUTO (`e2e` n : ciblage et visée libre, `e2e` p : barre rapide) |
| 3.5 | Les 20 pages numérotées remplies → `book_completed` | AUTO (`e2e` m : livre complet) |
| 3.6 | Toutes les 47 cartes s'obtiennent par leur voie prévue (achat, recette, fusion, butin, quête cachée, quête de PNJ, contextuel) | AUTO (`e2e` k et q, bilan `test_zz_bilan.gd` : 47/47) |
| 3.7 | Le livre est lisible, la visée d'une carte se comprend, les effets (projectiles, soins, boule de feu) se voient bien | **À LA MAIN** |
| 3.8 | Torche : rangée dans le livre, elle ne se consume pas (badge « 5:00 » grisé, signe pause) ; en main, le temps décompte ; rangée, il se fige ; rééquipée, elle reprend ; à 0 en main elle disparaît (« « Torche » a expiré. ») ; deux torches : seule celle en main brûle ; la Boule de feu prend la torche rangée la plus entamée ; sauvegarde, reconnexion (temps hors ligne non compté) et ancienne sauvegarde | AUTO (`tests/book/test_torch_lifetime.gd`, `tests/save/test_save.gd`, `tests/ui/test_quick_bar.gd`) ; **À LA MAIN** : le badge figé se lit bien |
| 3.9 | Livre complet (B) : chaque carte a une ligne « Usage » (Meule → établi du boulanger, Pain, Casque, Torche) ; glisser une carte non utilisable affiche une bulle « … ne s'utilise pas directement » et rien ne change ; Utiliser / Équiper / Ajouter aux favoris depuis le panneau ; refus lisible (« Carte en recharge ») ; dépôt sur la bande Équipement et sur la barre rapide du HUD | AUTO (`tests/ui/test_book_actions.gd`, `test_card_usage.gd`, `tests/book/test_book_use_stack.gd`) |
| 3.10 | À la souris, dans une vraie partie : double-clic pour équiper la torche, glisser une carte du livre vers la barre rapide en bas, glisser un favori hors de la barre ; les textes Usage se comprennent sans aide | **À LA MAIN** |

## 4. Combat

| # | Vérification | Comment |
|---|---|---|
| 4.1 | Les PV du monstre sont répliqués chez le client ; le monstre inscrit chaque attaquant dans sa table de menace | AUTO (`mp_test`) |
| 4.2 | Les PV max du monstre augmentent quand le second joueur s'engage | AUTO (`mp_test`) |
| 4.3 | Monstre tué à deux : `monster_killed` pour chacun, **butin personnel** pour chacun | AUTO (`mp_test`) |
| 4.4 | Règles spéciales : cyclope tué seulement par l'œil, monstre-arbre ×3 au feu, golem à la pioche, feu follet au filet de nuit | AUTO (`e2e` b, e, g, k butin, o) |
| 4.5 | Chaque attaque de monstre s'annonce (armement ≥ 0,5 s) et finit avant sa recharge | AUTO (`test_monster_base.gd`) |
| 4.6 | Crabe des grèves (contenu T21) : repos, attaque pinces levées, mort sur le dos, butin | CAPTURE (`06`, `07`, `08`) ; AUTO (`e2e` q) |
| 4.7 | On voit venir les coups et on peut les esquiver ; les dégâts semblent justes ; une meute de loups à deux reste jouable | **À LA MAIN** |
| 4.8 | Les monstres ne traversent plus les joueurs : arrêt au contact, coup porté quand même, joueur bloqué sans refus anti-téléport ; un cadavre ne bloque personne ; un monstre errant ne reste pas collé à un joueur | AUTO (`mp_test` contact monstre, `tests/monsters/test_monster_collision.gd`) |
| 4.9 | Sans arme : aucun geste, message « Aucune arme équipée » ; « vous vise » absent sur le pantin | AUTO (`tests/combat/test_combat.gd`, `test_monster_collision.gd`) |
| 4.10 | **À deux** : se faufiler au milieu d'une meute de loups ; la sensation de contact est-elle bonne (pas de saccade quand un loup arrive sur soi) ? | **À LA MAIN** |
| 4.11 | **Coups au contact** : collé à n'importe quel monstre (crabe, loup, monstre-arbre, golem, cyclope, feu follet, pantin), sans cible verrouillée, chaque arme touche ; monstre insensible (cyclope hors œil, feu follet hors filet) : message « Aucun effet : … » | AUTO (`tests/combat/test_melee_contact.gd`) ; CAPTURE (`collision_shots/02_coup_monstre_arbre.png`) ; **À LA MAIN** : frapper un monstre-arbre du bois central à la hache, barre de vie qui baisse |
| 4.12 | **Collisions des décors** : on bute contre les troncs d'arbres, rochers, rochers moussus, souches, troncs couchés et tentes de camp (dispersion et sites) ; on traverse herbes, fleurs, fougères, bruyère, roseaux, buissons, cailloux de lande ; la caméra ne passe pas à travers un tronc ; un rocher lancé ou un projectile s'arrête sur un tronc ; aucun obstacle sur les routes ni aux points d'apparition | AUTO (`tests/world/test_decor_collision.gd`, `test_decor_collision_session.gd`, `tests/sites`) ; CAPTURE (`collision_shots/01_bloque_tronc.png`) ; **À LA MAIN** : marcher en forêt et dans le bois central, sauter sur une souche, la caméra contre un tronc |
| 4.13 | **Visée libre** : toutes les cartes lancées (caillou, fronde, filet, boule de feu, rocher) partent vers le point central du réticule, sélection Tab ou non ; le projectile arrive sur le point visé à 5 m et à 30 m (pas de parallaxe de la caméra à l'épaule) ; cyclope sélectionné, réticule sur l'œil → « Dans l'œil ! », mort ; réticule sur le corps → 0 et « Aucun effet : Cyclope est insensible à ce coup » ; un monstre sélectionné derrière soi n'attire pas le tir ; une carte autoguidée (définition de test) suit la cible, au corps seulement ; direction NaN / nulle refusée (bad_dir) ; la fiche Usage dit « Visée libre : vise au réticule » | AUTO (`tests/combat/test_free_aim.gd`, `e2e` n, `tests/book/test_book_use.gd`, `tests/ui/test_card_usage.gd`, `mp_test` : caillou visé au réticule par le client, cible jointe ignorée, refus de la carte autoguidée de test) ; CAPTURE (`aim_shots/`, outil temporaire non versionné : réticule sur l'œil, caillou qui touche) |
| 4.14 | En jeu, à l'antre : poser le point du réticule sur l'œil du cyclope (de près puis de loin), lancer cailloux et fronde ; le point se voit sur le ciel et sur l'herbe ; le tir arrive où l'on vise | **À LA MAIN** |

## 5. Mort et réapparition

| # | Vérification | Comment |
|---|---|---|
| 5.1 | Choix « cimetière » → cimetière de la dernière ville à 50 % des PV ; après un repos payé, choix « taverne » → taverne à PV pleins ; aucune carte perdue | AUTO (`e2e` j : mort) |
| 5.2 | Un joueur sauvegardé mort revient au cimetière à PV pleins | AUTO (`tests/save`) |
| 5.3 | L'écran de mort s'affiche et ses choix marchent | AUTO (`tests/ui/test_death_screen.gd`) |
| 5.4 | **À deux** : l'un meurt pendant que l'autre continue le combat ; le monstre se retourne vers le survivant ; le mort réapparaît et revient aider | **À LA MAIN** |

## 6. Commerce

| # | Vérification | Comment |
|---|---|---|
| 6.1 | Achat de chaque carte vendue en magasin, par la recette de magasin réelle | AUTO (`e2e` k : achat) |
| 6.2 | Économie : Faux (15 J) avec la dotation, vente de blé, puis Hache (30 J) | AUTO (`e2e` l : économie) |
| 6.3 | Le choix « commerce » d'un dialogue garde la session de magasin ouverte | AUTO (`tests/interaction/test_interaction.gd`) |
| 6.4 | Vente de la Pince de crabe à Suzon (2 J) | AUTO (`Db.validate`, `test_story_data.gd`) ; **À LA MAIN** pour le parcours |
| 6.5 | **À deux** : les deux joueurs ouvrent le même magasin en même temps ; chacun paie avec son propre livre | **À LA MAIN** |
| 6.6 | La fenêtre de commerce est lisible : prix, manque de Jennys, refus | **À LA MAIN** |
| 6.7 | Cas « tout dans la hache » : 20 J + `q_pantin` (10 J) = 30 J dépensés dans la Hache ; couper les 4 arbres de la lisière ouest de Blémont, achever un monstre-arbre du Bois central à la hache, tout vendre à Basile (bûche 2 J, rondelle 4 J), acheter la Faux | AUTO (`e2e` l : 30 J dans la hache, puis la faux) |
| 6.8 | Chaque outil sur les vrais points de récolte des vrais lieux : refus sans l'outil, carte obtenue avec (faux, hache, pioche, cannes, mains nues, de nuit) ; meule sur l'établi de Blémont ; hache → rondelle, torche ×3 sur le monstre-arbre ; aucun outil sans usage | AUTO (`e2e` r : outils sur l'île réelle) |
| 6.9 | **Couper du bois** : hache équipée, près d'un arbre de la lisière ouest de Blémont ou du Bois central, l'invite « E — Couper du bois » s'affiche (sans hache : « Il faut Hache équipé ») ; 2 s plus tard la bûche arrive, l'arbre disparaît et sa souche reste ; il repousse 2 min après. Vendre les bûches à Basile, puis **acheter la Faux** avec le produit. Les arbres à couper se distinguent-ils assez du décor ? | **À LA MAIN** |
| 6.10 | Un débutant qui demande « Comment gagner des Jenny ? » à Anselme, ou « Comment me remplir la bourse ? » à Basile, sait-il quoi faire ensuite (vendre, couper du bois, monstres-arbres) ? | **À LA MAIN** |

## 7. Quêtes

| # | Vérification | Comment |
|---|---|---|
| 7.1 | Quêtes de PNJ par les vrais dialogues : Canne (Marius), Lettre (Gaspard → Orso), Meule (Lucette), Bottes (Rolan, 3 loups), Canne v2 (5 goujons) | AUTO (`e2e` d, k quête de PNJ) |
| 7.2 | Quêtes cachées : récoltes, tournée des taverniers, Carte au trésor | AUTO (`e2e` i, k quête cachée, k contextuel) |
| 7.3 | **Contenu T21** : Noé lance `q_pinces` ; trois crabes tués donnent des pinces ; la remise termine la quête ; +12 J | AUTO (`e2e` q : anse aux crabes) ; CAPTURE (`04_noe_invite`, `05_noe_dialogue`, `11_reprise…` avec le journal de quêtes) |
| 7.4 | La progression d'un objectif survit à une sauvegarde | AUTO (`tests/save`) |
| 7.5 | **À deux** : chacun a ses propres quêtes ; tuer un loup ensemble fait avancer `q_loups` des **deux** joueurs | **À LA MAIN** |
| 7.6 | Le journal de quêtes est lisible ; les textes des PNJ ont le bon ton | **À LA MAIN** |

## 8. Carte (touche M)

| # | Vérification | Comment |
|---|---|---|
| 8.1 | L'image de la carte suit le monde (biomes, lacs, villes, mer) ; chaque lieu du monde nommé | AUTO (`tests/map/test_map.gd`) |
| 8.2 | La carte s'ouvre en jeu ; la lande et l'Anse aux Crabes y figurent | CAPTURE (`09_carte.png`) |
| 8.3 | La mini-carte affiche le nom du lieu où l'on entre | CAPTURE (`02_anse_arrivee.png` : « Anse aux Crabes ») |
| 8.4 | **À deux** : chacun ouvre et ferme sa carte sans gêner l'autre ; la souris revient au jeu. La carte ne montre que son propre joueur : l'autre n'y figure pas (non prévu au squelette) | **À LA MAIN** |
| 8.5 | Chaque PNJ est une flèche (pointe en bas) sur la carte et la mini-carte, à sa place dans la scène de son site ; nom au survol ou de près ; PNJ d'une quête active (à qui parler, remettre, marchand qui vend la carte demandée) en or avec « ? », PNJ qui propose une quête pas encore prise avec « ! » | AUTO (`tests/map/test_map_quests.gd`) ; **À LA MAIN** à l'œil |
| 8.6 | Quêtes `q_loups` + `q_goujons` (ou `q_meule`) prises : cercle rouge nommé « Loup » au Camp de l'Ouest et au Bois central, cercle violet « Goujon » à Port-Goujon (« Blé » au sud de Blémont), légende en bas à droite ; le journal indique « (voir la carte) » ; un objectif atteint ou une quête rendue fait disparaître son cercle. Aucune quête cachée ne se dessine | AUTO (`tests/map/test_map_quests.gd`) ; **À LA MAIN** : lisibilité en 1280×720 |
| 8.7 | Mini-carte : un PNJ de quête active ou une zone de quête hors du cadre est indiqué par une flèche au bord, qui disparaît quand on y arrive ; la mini-carte ne redessine pas à l'arrêt | AUTO (`tests/map/test_map_quests.gd`) ; **À LA MAIN** |

## 9. Sauvegarde et reprise

| # | Vérification | Comment |
|---|---|---|
| 9.1 | Aller-retour complet identique ; reconnexion sans redonner la dotation ni refaire une quête | AUTO (`tests/save`) |
| 9.2 | Déconnexion → joueur sauvegardé ; sauvegarde périodique ; fichiers corrompus mis à l'écart sans écraser | AUTO (`tests/save`) |
| 9.3 | Partie solo quittée puis relancée : même position, mêmes cartes, quête `q_pinces` toujours active | CAPTURE (`11_reprise_apres_sauvegarde.png`) + journal de capture « REPRISE OK » |
| 9.4 | **À deux** : le client quitte puis revient ; il retrouve sa position, ses cartes, ses quêtes ; l'hôte n'a rien perdu | **À LA MAIN** |
| 9.5 | **L'hôte** quitte et relance l'hébergement ; le monde (points de récolte, etc.) est repris ; le client se reconnecte | **À LA MAIN** |

## 10. Contenu ajouté sans code (T21)

| # | Vérification | Comment |
|---|---|---|
| 10.1 | La lande, au sud de Blémont : relief, rochers épars, mer au sud | CAPTURE (`01_frontiere_prairie_lande.png`, `03_anse_greve_crabes.png`) |
| 10.2 | L'Anse aux Crabes : grève, panneau, cabane de Noé, 3 crabes | CAPTURE (`02_anse_arrivee.png`, `03_anse_greve_crabes.png`) |
| 10.3 | La frontière prairie–lande : couleurs et route fondues sur ±32 m, sans marche ; est-ce agréable à l'œil ? | **À LA MAIN** ; AUTO (`tests/world/test_world_gen.gd`, fondu) |
| 10.4 | Suivre la route de l'anse depuis la route Blémont–Port-Goujon : est-ce assez clair ? | **À LA MAIN** ; AUTO (`tests/sites/test_sites.gd`, routes) |
| 10.5 | La mer se prolonge jusqu'à l'horizon sans coupure ; les lacs ont leur propre teinte sur la mini-carte et la carte M | AUTO (`tests/world/test_world.gd`, `tests/map/test_map.gd`) ; **À LA MAIN** à l'œil |

## 11. Menu Options et menu pause

| # | Vérification | Comment |
|---|---|---|
| 11.1 | Onglets Graphismes, Son, Contrôles générés depuis le schéma de `Settings` (un widget par réglage) ; un widget appelle `Settings.set_value` ; les widgets suivent `value_changed` ; préréglages ; « Par défaut » par onglet ; taille de la fenêtre grisée hors mode fenêtré ; curseur enregistré au relâchement | AUTO (`tests/ui/test_options_menu.gd`) |
| 11.2 | Échap sans rien d'ouvert ouvre le menu pause, Échap le referme ; Options depuis la pause puis retour à la pause (Échap ou « Fermer ») sans à-coup du curseur ; confirmation de l'hôte avec d'autres joueurs ; la mort ferme la pause | AUTO (`tests/ui/test_pause_menu.gd`, `tests/ui/test_hud_input.gd`) |
| 11.3 | Le menu Options est lisible en 1280 × 720 et à 150 % d'interface (rien de coupé, défilement) ; infobulles des réglages | CAPTURE (outil temporaire, non versionné) ; **À LA MAIN** |
| 11.4 | Plein écran fenêtré, plein écran exclusif puis retour en fenêtré : la fenêtre reprend la taille choisie, centrée ; changer la taille de la fenêtre en fenêtré | **À LA MAIN** |
| 11.5 | Glisser « Taille de l'interface » : seule la valeur bouge pendant le glissement, l'interface change au relâchement ; flèches du clavier sur un curseur focalisé | **À LA MAIN** |
| 11.6 | Préréglages Bas → Ultra : différence visible (ombres, netteté, distance de vue) et fluidité ; volumes et « Couper le son hors de la fenêtre » à l'oreille | **À LA MAIN** |
| 11.7 | En jeu : Échap ouvre la pause (le monde continue, la souris est libre) ; « Reprendre » rend la souris à la caméra ; « Options » puis Échap revient à la pause | **À LA MAIN** |
| 11.8 | « Quitter vers le menu principal » en solo puis relancer : progression reprise ; « Quitter le jeu » ferme proprement | **À LA MAIN** |
| 11.9 | **À deux** : l'hôte choisit « Quitter » → confirmation dans le panneau ; « Annuler » ne fait rien ; confirmé, le client revient au menu avec « Connexion au serveur perdue. » et retrouve sa progression à la reconnexion. Le client qui quitte ne gêne pas l'hôte | **À LA MAIN** |
| 11.10 | Menu pause = point d'entrée : boutons « Livre », « Journal des quêtes », « Carte » avec la touche actuelle (mise à jour après un remappage) ; chacun ouvre son panneau par le chemin de la touche et ferme la pause sans à-coup du curseur ; Échap ferme ce panneau et rend le jeu ; bouton « Menu (Échap) » du HUD et son aide des touches ; journal des quêtes (J) : quêtes visibles en cours et terminées, jamais les cachées ; écran de mort prioritaire | AUTO (`tests/ui/test_hub_menu.gd`) ; CAPTURE (outil temporaire, non versionné : HUD, pause, journal, livre, carte à 75, 100 et 150 %) |
| 11.11 | Sans connaître ses touches : repérer « Menu (Échap) » en haut à gauche, ouvrir la pause, ouvrir livre, journal et carte depuis elle ; cliquer « Menu » carte ouverte ; l'aide des touches reste discrète en jouant ; J ouvre et ferme le journal | **À LA MAIN** |

---

## Résumé : à jouer à la main

1. Connexion entre deux postes réels, fluidité du mouvement de l'autre, refus d'une mauvaise adresse (1.5, 1.6).
2. Tutoriel lu et compris par un débutant, pantin frappé à deux (2.4, 2.5).
3. Lisibilité du livre, de la visée et des effets ; actions du livre complet à la souris (3.7, 3.10).
4. Ressenti du combat : esquive, dégâts, meute à deux, contact avec les monstres (4.7, 4.10) ; coups au contact du monstre-arbre, décors solides en forêt (4.11, 4.12).
5. Mort de l'un pendant le combat de l'autre, puis retour (5.4).
6. Magasin ouvert par les deux en même temps ; lisibilité ; vente de pinces à Suzon (6.4–6.6).
7. Quêtes propres à chacun ; loup tué à deux qui compte pour les deux ; ton des textes (7.5, 7.6).
8. Carte M ouverte et fermée par chacun, sans gêner l'autre (8.4) ; flèches des PNJ, cercles des quêtes et flèches de bord lisibles (8.5–8.7).
9. Reprise du client puis de l'hôte après un départ (9.4, 9.5).
10. Frontière de biome, route de l'anse, mer à l'horizon, à l'œil (10.3–10.5).
11. Menus : Options lisibles, plein écran et retour, glissement de la taille de l'interface, préréglages et sons ; pause en jeu, quitter vers le menu ou le jeu, confirmation de l'hôte à deux ; pause comme point d'entrée, bouton « Menu » et journal des quêtes (11.3–11.11).
