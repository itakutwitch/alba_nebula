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

## Étape 2 : pièges, décors, étoiles, slimes et vies (fait)

## Étape 3 : les boss (fait)
- Grand Slime (Jardin 3), Reine Taupe (Givre 3), Chevalier d'Ombre (Forteresse 3), 3 points de vie chacun.
- Chacun libère une étoile violette. Une mort remet le boss à zéro.

## Étape 4a : écran titre, sauvegardes, Comet et menus (fait)
- Écran titre avec 3 fichiers (copier, effacer). Sauvegarde automatique dans le dossier utilisateur de Godot.
- Le Comet : dômes du Jardin, du Givre et de la Forteresse (verrouillés dans l'ordre). Devant un dôme ouvert,
  le bouton de saut ouvre le choix des 3 étoiles, qui se débloquent dans l'ordre.
- Une étoile ramène sur le Comet devant le dôme de sa galaxie. Étoiles vertes après le Chevalier.
- Menu pause (Entrée, Échap ou Start) : reprendre, retour sur le Comet, volumes, menu principal.

## Étape 4b : Lyra, télescope, plume et petit guide (fait)
- Lyra sur le pont du Comet : elle se tourne vers Alba, parle (bouton de saut) et rit quand Alba tournoie près d'elle.
  Elle accueille un nouveau fichier et annonce chaque dôme débloqué.
- Le télescope de la proue : indices après le Chevalier, puis la Voie des Astres avec les 9 étoiles vertes.
- La bibliothèque du coin lecture : le petit guide des commandes et des sauts (touches réelles du clavier).
- La plume marron (après la Voie des Astres) : vol libre de 40 s sur le Comet, haut/bas inversés, saut pour accélérer.

## Étape 4c : musique et sons (fait)
- Les musiques du jeu navigateur (valse du Comet, Épique, valse douce, Forteresse, boss, boss final,
  Voie des Astres, envol, champ de fleurs) sont rendues depuis son moteur Web Audio dans `audio/*.ogg`, en boucle.
- Jingle d'étoile, clochettes des étoiles vertes, pièges à pics, et tous les petits sons (sauts, tournoiement, menus).
- Les volumes du menu pause règlent les bus « Music » et « SFX ».

## Commandes
| Action | Clavier | Manette |
|---|---|---|
| Bouger | Z Q S D (AZERTY) / W A S D, flèches | stick gauche |
| Sauter | Espace | A |
| Tournoyer | E ou Maj | X |
| S'accroupir / charge au sol | C ou Ctrl | LT |
| Recentrer la caméra | A (AZERTY) / Q (QWERTY) | LB |
| Pause | Entrée ou Échap | Start |

## Organisation
- `scripts/bodies.gd` : les mondes (plateaux de formes D/B, planètes) et leurs calculs.
- `scripts/level.gd` : construction visuelle d'un niveau et ce qui bouge.
- `scripts/alba.gd` : physique d'Alba, sauts, caméra, modèle provisoire.
- `scripts/things.gd` : décors, pièges, étoiles, étoiles propulseurs, slimes.
- `scripts/bosses.gd` : les trois boss.
- `scripts/hub.gd` : le Comet, ses dômes, le télescope et la plume.
- `scripts/npc.gd` : Lyra.
- `scripts/save.gd` : les 3 fichiers de sauvegarde et les volumes.
- `scripts/ui.gd` : écran titre, choix des étoiles d'un dôme, menu pause, boîte de dialogue.
- `scripts/audio.gd` : musique (fondus enchaînés) et sons.
- `audio/` : musiques et effets rendus depuis le jeu navigateur.
- `scripts/main.gd` : chargement des niveaux, commandes, ciel.

Le dossier `.godot/` est le cache de Godot : il est ignoré par git et se recrée tout seul.
