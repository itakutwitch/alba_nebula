# Alba Nebula : version Godot (portage en cours)

Projet Godot 4.3 placé à côté du jeu navigateur (`../index.html`), qui reste la version de référence pendant le portage.

## Ouvrir le projet
1. Installe Godot 4.3 (ou plus récent, version standard).
2. Dans le gestionnaire de projets : **Importer**, puis choisis `alba_nebula/godot/project.godot`.
3. Appuie sur **F5** pour lancer.

## Étape 1 : déplacements d'Alba et caméra (fait)
- Les niveaux viennent du jeu navigateur : `levels/levels.json` est exporté automatiquement
  (plateaux plats, planètes rondes, plateformes mobiles, barres tournantes).
- Alba (forme provisoire) : marche, saut, double et triple saut, saut en longueur, saut arrière,
  salto latéral, tournoiement, accroupi, charge au sol, prise de rebord, gravité qui change de monde.
- Caméra : souris (clic dans la fenêtre pour la capturer, Échap pour la libérer), stick droit, recentrer.

## Commandes
| Action | Clavier | Manette |
|---|---|---|
| Bouger | Z Q S D (AZERTY) / W A S D, flèches | stick gauche |
| Sauter | Espace | A |
| Tournoyer | E ou Maj | X |
| S'accroupir / charge au sol | C ou Ctrl | LT |
| Recentrer la caméra | A (AZERTY) / Q (QWERTY) | LB |
| Niveau suivant (test) | Tab (Maj+Tab : précédent) | Select |
| Revenir au départ (test) | R | |

## Organisation
- `scripts/bodies.gd` : les mondes (plateaux de formes D/B, planètes) et leurs calculs.
- `scripts/level.gd` : construction visuelle d'un niveau et ce qui bouge.
- `scripts/alba.gd` : physique d'Alba, sauts, caméra, modèle provisoire.
- `scripts/main.gd` : chargement des niveaux, commandes, ciel.

Le dossier `.godot/` est le cache de Godot : il est ignoré par git et se recrée tout seul.
