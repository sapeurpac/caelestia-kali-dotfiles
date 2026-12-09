# Patches du shell Caelestia

Ces patches modifient le **code source upstream** de Caelestia
(<https://github.com/caelestia-dots/shell>), cloné par défaut dans
`~/.config/quickshell/caelestia-src`. Ils ne font pas partie de `~/.config`
et doivent être réappliqués **après chaque mise à jour** de Caelestia.

`install.sh` les applique automatiquement si le clone est présent
(`git apply`, avec repli `--3way` en cas de divergence upstream).

| Patch | Fichiers | Effet |
|-------|----------|-------|
| `lock-pfp-wallpaper.patch` | `modules/lock/center/ProfilePic.qml` | Le médaillon central de l'écran de verrouillage affiche le **fond d'écran courant en net** (au lieu de `~/.face`). |
| `nexus-wifi-password.patch` | `modules/nexus/**`, `services/Nmcli.qml`, `utils/NetworkConnection.qml` | Ajoute un **champ mot de passe Wi-Fi** dans Nexus (connexion aux réseaux protégés depuis le panneau réseau). |
| `qt610-compat.patch` | `components/controls/StyledSpinBox.qml`, `modules/lock/center/InputField.qml`, `modules/nexus/common/*` | Corrections de **compatibilité Qt 6.10** (API dépréciées / signatures changées). |

## Base upstream testée

Ces patches ont été générés et validés contre le commit upstream
`454f46da`. Sur une version upstream plus récente, `git apply --3way`
tente une fusion ; en cas de conflit, applique-les à la main (les
diffs sont petits et lisibles) puis régénère-les :

```bash
cd ~/.config/quickshell/caelestia-src
git diff -- <fichiers_du_patch> > /chemin/vers/patches/<nom>.patch
```

## Application manuelle

```bash
cd ~/.config/quickshell/caelestia-src
git apply /chemin/vers/patches/qt610-compat.patch
git apply /chemin/vers/patches/nexus-wifi-password.patch
git apply /chemin/vers/patches/lock-pfp-wallpaper.patch
```
