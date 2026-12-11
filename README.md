<p align="center">
  <img src="logo.png" alt="Logo GI2N" width="240">
</p>

# GI2N Universal Edition Manager

**Version 1.1 · Windows · PowerShell**

Un outil portable pour configurer localement les options d’édition dans les runners compatibles avec le réglage `owned_addons`.

## Téléchargement

**[Télécharger GI2N Universal Edition Manager v1.1 (ZIP)](./GI2N-Universal-Edition-Manager-v1.1.zip?raw=true)**

Télécharge l’archive, extrais le dossier, puis lance **GI2N Universal Edition Manager.cmd**.

## Utilisation

1. Ferme le jeu et le runner.
2. Extrais tous les fichiers du ZIP dans un même dossier.
3. Double-clique sur `GI2N Universal Edition Manager.cmd`.
4. Choisis une option du menu et indique le chemin complet du dossier du runner.
5. Relance le jeu pour vérifier la prise en compte du réglage.

| Option | Menu | Action |
| --- | --- | --- |
| 1 | Restore Ultimate Edition | Ajoute le réglage local Ultimate Edition. |
| 2 | Restore Pre-Order Bonuses | Ajoute le réglage local des bonus de précommande. |
| 3 | Restore Both Editions | Ajoute les deux réglages. |
| 4 | Restore Original Files | Restaure les réglages sauvegardés par GI2N. |
| 5 | Exit | Ferme le programme. |

Les options 1 à 3 conservent les identifiants déjà configurés. L’option 4 permet de revenir à l’état sauvegardé.

## Compatibilité

- Windows avec Windows PowerShell 5.1.
- Runner exposant l’interface `owned_addons` reconnue par le programme.
- Profil GTA VI présent dans `data\7952987A\settings.ini` ou `donnees\7952987A\settings.ini`. Lance d’abord le runner une fois pour créer le profil.

Si le runner ou le profil n’est pas reconnu, le programme affiche un message d’incompatibilité sans modifier la configuration.

## Sauvegarde et restauration

Avant la première modification, GI2N enregistre une sauvegarde dans `.gi2n-editions`, à l’intérieur du dossier du runner. Conserve ce dossier pour pouvoir utiliser l’option 4. Le programme contrôle l’intégrité de la sauvegarde et signale les conflits de réglages.

## Fichiers

- `GI2N Universal Edition Manager.cmd` : lanceur à ouvrir par double-clic.
- `GI2N Universal Edition Manager.ps1` : programme PowerShell.

Garde ces deux fichiers ensemble, avec leurs noms d’origine.

## Fonctionnement

GI2N modifie uniquement le réglage local `owned_addons` du profil pris en charge. Il ne vérifie pas les achats Xbox et ne garantit pas la disponibilité effective des contenus dans le jeu. Aucun fichier de jeu, runner ou contenu additionnel n’est fourni dans ce dépôt.
