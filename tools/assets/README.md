# Outillage d'assets : Codex, Blender sans interface, .glb, Godot

Chaîne prouvée de bout en bout (T23) sur Blender 5.2.2, Godot 4.7.2, Codex CLI 0.163. Contrat : `docs/ARCHITECTURE.md` §17.
Modèles d'essai de référence : `tools/blender/lib/proof_prop.py` (tonneau statique, 220 triangles) et
`tools/blender/lib/proof_dummy.py` (mannequin animé, 128 triangles, `idle`, `run`, `attack`). Lis-les : ils montrent
l'usage de `pi_common`.

## Commandes validées (PowerShell, depuis la racine du worktree)

| Besoin | Commande | Résultat |
|---|---|---|
| Construire un modèle | `powershell -File tools\assets\build.ps1 tools\blender\<catégorie>\<nom>.py` | code 0 et `BUILD OK : <glb>` ; code 1 si Blender sort en erreur, si une trace Python apparaît, si le script n'annonce aucun export, ou si un `.glb` annoncé manque. Journal complet : `.verify\build_<nom>.log`. |
| Contrôler un statique | `powershell -File tools\assets\check_glb.ps1 assets\models\<catégorie>\<nom>.glb` | importe dans Godot, affiche triangles, boîte, nœuds, animations ; code 1 si budget dépassé. |
| Contrôler un monstre | `powershell -File tools\assets\check_glb.ps1 assets\models\monsters\<nom>.glb -Animated` | en plus : `idle`, `run`, `attack` obligatoires, `attack` entre 0,7 et 1,2 s. |
| Exiger des animations nommées | ajouter `-Require idle,walk,...` | chaque animation nommée doit exister (code 1 sinon), sans contrôle de durée ; `-Animated` garde son sens. |
| Budget hors catégorie | ajouter `-Budget <triangles>` | par défaut : props/decor 500, items 300, characters/monsters 1500, buildings 3000. |
| Autotest de l'outillage | `powershell -File tools\assets\selftest.ps1` | reconstruit les modèles d'essai et teste les cas d'échec ; code 0. |
| Blender brut | `& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python-exit-code 1 --python <script.py>` | sans `--python-exit-code 1`, une erreur Python laisse le code de sortie à 0. |
| Codex écrit un script | voir ci-dessous | |

Plusieurs `build.ps1` et plusieurs Codex en parallèle : vérifié (deux Blender simultanés, aucune collision).
`check_glb.ps1` lance l'import Godot du worktree (incrémental) : chaque worktree a son `.godot/`.

## Codex : la commande qui marche

```powershell
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
Get-Content <fiche.md> -Raw -Encoding UTF8 | codex exec -s workspace-write -c 'windows.sandbox="unelevated"' -C . -
```

Constats sur ce poste :
- **`-s workspace-write` seul ne suffit pas** : Codex affiche `sandbox: read-only` et rejette toute commande
  (« blocked by policy »), sans rien écrire. `-c 'windows.sandbox="unelevated"'` rétablit `workspace-write`
  (écriture limitée au dossier du worktree). Pas besoin de toucher à `~/.codex/config.toml`.
- **`$OutputEncoding` en UTF-8** : sans lui, les accents de la fiche arrivent en `?` (Codex comprend quand même).
- **Codex peut lancer Blender** depuis son bac à sable s'il connaît le chemin de `blender.exe` ; une fois il a
  répondu « Blender introuvable dans le PATH » : donne-lui le chemin dans la fiche. Ses rendus et ses `.glb` ne
  prouvent rien : relance toujours `build.ps1` toi-même.
- Codex écrit parfois avec un chemin relatif qui part du mauvais dossier : il se corrige tout seul. Ne colle jamais
  son journal dans le dépôt (il contient des chemins absolus).
- Compte 1 à 3 minutes par modèle. Un défaut se corrige par une fiche courte ciblée (« à l'image 10, le bras part vers
  +Y au lieu de −Y ; mets tel angle ») : un aller-retour a suffi sur le mannequin.
- Lance Codex depuis la racine du worktree (`-C .`), jamais en accès complet.

## Ce qui est vrai de Blender 5.2 headless ici

- Rendu : **Cycles sur processeur**, 512 px, 16 échantillons, un rendu de quelques secondes. Pas de fenêtre. (`pi_common._setup_render`.)
- Export : `export_scene.gltf`, GLB, `export_yup=True`. Pour un modèle animé : `export_animation_mode='NLA_TRACKS'`
  (+ `export_force_sampling=True`). `pi.export_glb(chemin, animated=True)` fait tout ça.
- `ACTIONS` donne aussi les bons noms ; `ACTIVE_ACTIONS` n'exporte **aucune** animation (aucune action active après
  la mise en pistes). Reste en `NLA_TRACKS`.
- Un script de lot appelle `pi.export_glb(...)` **avant** `pi.render_views(...)` (les rendus ajoutent sol et lumière).
- Les chemins passés à `pi_common` sont relatifs au dépôt ; les lignes `PI_EXPORT:` et `PI_RENDER:` de la sortie sont
  lues par `build.ps1`.
- Piège des os : dans `pi.key_pose`, `loc` et `rot` sont dans les axes **locaux** de l'os. Os vertical (créé tête en
  bas, queue en haut) : monter = `loc (0, +d, 0)` (pas Z). Une partie qui pend (−Z) part vers l'arrière (+Y) avec
  `rot (+a, 0, 0)` et vers l'avant (−Y) avec `rot (−a, 0, 0)`.
- Après `make_animation`, la pose est remise au repos (`pi.reset_pose`) : les rendus ne gardent pas de pose résiduelle.
- Les rendus de contrôle sont dans `.verify/renders/<catégorie>/` : `<nom>_front|side|threeq.png`, et
  `<nom>_<anim>_f<image>.png` (vue de côté, caméra à +X : l'avant du modèle, −Y, est à gauche de l'image).

## Ce que Godot 4.7 fait du .glb

- Les noms d'animations sont conservés **tels quels** (`idle`, `run`, `attack`), sans animation `RESET` ajoutée.
- Durée = (dernière image − première) / 24 : `attack` 0 → 20 dure 0,833 s ; `idle` 0 → 24 : 1,0 s ; `run` 0 → 12 : 0,5 s.
  L'image 10 tombe à 0,417 s (`ATTACK_IMPACT_T` vaut 0,4).
- Arbre importé du mannequin : racine `Node3D` > `proof_dummy_arm` (armature) > `Skeleton3D` > `proof_dummy` (maillage),
  et un `AnimationPlayer` enfant direct de la racine. Un objet vide Blender (ex. `zone_eye`) : comportement non vérifié ici, à contrôler avec check_glb (liste des nœuds).
- Avant (−Y Blender) → +Z Godot (glTF : x, z, −y). Origine au sol conservée (bas de la boîte à y = 0).
- Import via `load("res://assets/models/.../x.glb")` → `PackedScene` (nécessite l'import : `verify.ps1` et
  `check_glb.ps1` le font). Les `.glb.import` sont versionnés comme le reste.

## Modèle de fiche pour Codex (à copier, une par modèle ; remplir les `<...>`)

````markdown
# Fiche : <nom du modèle> (premier jet)

Tu écris UN script Python Blender (bpy, Blender 5.2) : `tools/blender/<catégorie>/<nom>.py`.
Tu n'écris AUCUN autre fichier. Ne modifie pas `tools/blender/lib/pi_common.py` : lis-le d'abord en entier, tu t'en sers.
Lis aussi `tools/blender/lib/proof_dummy.py` (exemple complet d'un modèle animé) ou `proof_prop.py` (statique).

## Obligations
- Début du script (le dossier du script est tools/blender/<catégorie>/) :
  ```
  import os, sys
  sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
  import pi_common as pi
  ```
- Fonctions de `pi_common` : `pi.reset_scene()`, `pi.box/cylinder/cone/sphere(...)`, `pi.empty(...)`, `pi.join(...)`,
  `pi.count_triangles(...)`, `pi.export_glb(chemin, animated=<True pour un monstre>)`, `pi.render_views(...)`.
  Monstre en plus : `pi.assign_part(objet, os)` AVANT `pi.join`, `pi.make_armature(...)`, `pi.bind(maillage, armature)`,
  `pi.make_animation(armature, nom, {image: pose})`, `pi.render_animation_frames(...)`.
  Couleurs seulement parmi `pi.PALETTE` (matériaux `mat_<couleur>`). Pas de textures.
- Chemins relatifs au dépôt, jamais absolus. Sortie : `assets/models/<catégorie>/<nom>.glb`.
- Ordre : construire, animer, `export_glb`, puis les rendus.
- Rendus : `pi.render_views("<catégorie>", "<nom>")` ; pour chaque animation
  `pi.render_animation_frames("<catégorie>", "<nom>", <anim>, [début, milieu_ou_impact, fin])`.
- Teste ton script : `"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python-exit-code 1 --python tools/blender/<catégorie>/<nom>.py` depuis la racine du dépôt. Dis si tu as pu le lancer.
- Si le script échoue, `pi.fail("message")` plutôt qu'un silence.

## Modèle
- Dimensions : <hauteur> m de haut, <largeur> m de large. Origine au sol, au centre (le bas est à z = 0, Z haut).
  Avant du modèle vers −Y Blender. Budget : <n> triangles au plus (affiche le compte).
- Parties (centre de la forme ; taille en mètres ; couleur de la palette) :
  1. `<nom>` : <boîte|cylindre|sphère|cône> <dimensions>, centre (x, y, z), `<couleur>`. Os : `<os>`.
- Zones spéciales : objet vide `zone_<nom>` en (x, y, z).
- (Monstre) Armature `<nom>_arm`, 4 à 8 os rigides, coordonnées monde (tête, queue), parent.
- (Monstre) Axes locaux : `loc` et `rot` de `pi.key_pose` sont dans les axes de l'os. Os vertical : monter = loc (0, +d, 0) ;
  une partie qui pend part vers l'avant (−Y) avec rot (−a, 0, 0) et vers l'arrière avec rot (+a, 0, 0).
- (Monstre) Animations, 24 images par seconde, noms EXACTS, tous les os animés présents dans chaque image clé :
  `idle` 0 → 24 (première = dernière pose), `run` 0 → 12 (première = dernière), `attack` 0 → 20 avec IMPACT à
  l'image 10, retour au repos à la fin ; poses : image par image, os par os, angles en degrés.

## Réponse
Quelques lignes : fichier écrit, triangles comptés, Blender lancé ou non.
````

Une fiche ne contient ni nom, ni e-mail, ni chemin utilisateur. Un lot de 3 à 5 modèles simples peut partager une fiche
(un script par modèle).
