# Rôle : constantes des couches physiques (valeurs de bit), nommées aussi dans project.godot — ARCHI §11.
# Exécution : les deux (serveur et client).
class_name Layers
extends RefCounted

const WORLD := 1          # couche 1 : terrain, bâtiments, décors
const PLAYER := 2         # couche 2 : corps des joueurs
const MONSTER := 4        # couche 3 : corps des monstres
const HURTBOX := 8        # couche 4 : zones de touche
const INTERACTABLE := 16  # couche 5 : zones d'interaction
const PROJECTILE := 32    # couche 6 : projectiles
const NPC := 64           # couche 7 : corps des PNJ
const CAMERA := 128       # couche 8 : décors hauts sans collision de déplacement (parasols…) qui arrêtent seulement la caméra (G2)
