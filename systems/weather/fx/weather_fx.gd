# Rôle : BOUCHON provisoire des effets visuels de la météo (ciel nuageux, pluie, éclairs) — ARCHI §15.1.
# Remplacé par la version complète livrée à part (même chemin, même API, même class_name). Ne fait rien.
# Exécution : client avec affichage seulement (World ne l'instancie pas sans affichage).
class_name WeatherFx
extends Node3D


## Appelée une fois par World : la version complète remplace le matériau du ciel de env.sky.
func setup(_env: Environment, _sun: DirectionalLight3D) -> void:
	pass


## Appelée chaque image par World ; camera peut être null.
func apply(_s: WeatherSample, _camera: Camera3D) -> void:
	pass
