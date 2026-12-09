#!/usr/bin/env bash
#
# install.sh — Reconstruit l'environnement Hyprland + Caelestia sur une Kali standard.
#
# Usage :
#   ./install.sh            # sauvegarde l'existant puis pose les dotfiles (symlinks)
#   ./install.sh --copy     # idem mais copie les fichiers au lieu de symlinks
#   ./install.sh --deps     # installe en plus les paquets apt disponibles
#   ./install.sh --deps --copy
#
# Ne touche JAMAIS à tes secrets : ce dépôt ne contient que de la config visuelle
# et des patches du shell Caelestia (aucun mot de passe / clé).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_SRC="$REPO/config"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.config-backup-$STAMP"
MODE="link"
WITH_DEPS=0

for arg in "$@"; do
  case "$arg" in
    --copy) MODE="copy" ;;
    --deps) WITH_DEPS=1 ;;
    -h|--help) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Argument inconnu : $arg" >&2; exit 1 ;;
  esac
done

say()  { printf '\033[38;5;75m::\033[0m %s\n' "$*"; }
warn() { printf '\033[38;5;214m!!\033[0m %s\n' "$*"; }
ok()   { printf '\033[38;5;78m ✓\033[0m %s\n' "$*"; }

# ----------------------------------------------------------------------------
# 1. Dépendances apt (optionnel : --deps)
# ----------------------------------------------------------------------------
APT_PKGS=(
  hyprland                # compositeur Wayland
  foot fuzzel kitty       # terminal, lanceur, terminal 2
  cava btop fastfetch     # visualiseur audio, moniteur, infos système
  fish                    # shell
  qt6ct qt5ct             # thèmes Qt
  qt6-style-kvantum qt5-style-kvantum
  gnome-themes-extra      # fournit Arc-Dark / préférence sombre
  python3-venv python3-pip
  grim slurp wl-clipboard # captures + presse-papier Wayland
  brightnessctl playerctl # médias / rétroéclairage (keybinds)
  fonts-firacode          # police mono de secours
  jq git curl
)

if [ "$WITH_DEPS" -eq 1 ]; then
  say "Installation des paquets apt disponibles sur Kali…"
  sudo apt-get update
  # on installe au mieux : un paquet manquant n'arrête pas tout
  for p in "${APT_PKGS[@]}"; do
    sudo apt-get install -y "$p" 2>/dev/null && ok "$p" || warn "$p indisponible via apt (voir section manuelle)"
  done
else
  say "Étape dépendances ignorée (relance avec --deps pour les installer)."
fi

# ----------------------------------------------------------------------------
# 2. Sauvegarde de l'existant
# ----------------------------------------------------------------------------
say "Sauvegarde des configs existantes dans $BACKUP"
mkdir -p "$BACKUP"
while IFS= read -r -d '' item; do
  rel="${item#"$CONFIG_SRC"/}"          # ex: hypr, foot/foot.ini
  top="${rel%%/*}"                       # dossier applicatif de 1er niveau
  dst="$HOME/.config/$top"
  if [ -e "$dst" ] && [ ! -e "$BACKUP/$top" ]; then
    cp -a "$dst" "$BACKUP/$top"
  fi
done < <(find "$CONFIG_SRC" -mindepth 1 -maxdepth 1 -print0)
# starship.toml est un fichier, pas un dossier
[ -e "$HOME/.config/starship.toml" ] && cp -a "$HOME/.config/starship.toml" "$BACKUP/" || true
ok "Sauvegarde faite (restaurable depuis $BACKUP)"

# ----------------------------------------------------------------------------
# 3. Pose des dotfiles
# ----------------------------------------------------------------------------
place() {  # $1 = source dans le dépôt, $2 = destination
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  rm -rf "$dst"
  if [ "$MODE" = "link" ]; then ln -s "$src" "$dst"; else cp -a "$src" "$dst"; fi
}

say "Pose de la configuration (mode : $MODE)…"
# Dossiers applicatifs de ~/.config
for d in "$CONFIG_SRC"/*/; do
  name="$(basename "$d")"
  place "${d%/}" "$HOME/.config/$name"
  ok "~/.config/$name"
done
# Fichiers isolés de ~/.config
place "$CONFIG_SRC/starship.toml" "$HOME/.config/starship.toml"; ok "~/.config/starship.toml"

# Scripts du HOME
install -Dm755 "$REPO/home/autowall.sh" "$HOME/autowall.sh"; ok "~/autowall.sh"

# ----------------------------------------------------------------------------
# 4. Substitution des chemins dépendant du HOME
# ----------------------------------------------------------------------------
# shell.json contient un chemin absolu (JSON = pas d'expansion ~). On le fige
# sur le HOME courant. En mode symlink on édite une vraie copie pour ne pas
# modifier le dépôt.
SHELL_JSON="$HOME/.config/caelestia/shell.json"
if [ -L "$HOME/.config/caelestia" ]; then
  warn "caelestia/ est un symlink → copie de shell.json pour y figer le HOME"
  tmp="$(mktemp)"; sed "s#__HOME__#$HOME#g" "$SHELL_JSON" > "$tmp"
  # remplace le lien par un vrai dossier éditable
  realdir="$(readlink -f "$HOME/.config/caelestia")"
  rm "$HOME/.config/caelestia"; cp -a "$realdir" "$HOME/.config/caelestia"
  sed -i "s#__HOME__#$HOME#g" "$HOME/.config/caelestia/shell.json"; rm -f "$tmp"
else
  sed -i "s#__HOME__#$HOME#g" "$SHELL_JSON"
fi
ok "shell.json : wallpaperDir → $HOME/Pictures/wallpaper"

# ----------------------------------------------------------------------------
# 5. Dossiers et pywal
# ----------------------------------------------------------------------------
mkdir -p "$HOME/Pictures/wallpaper"
if [ ! -x "$HOME/.local/pywal_venv/bin/wal" ]; then
  say "Création du venv pywal (~/.local/pywal_venv)…"
  python3 -m venv "$HOME/.local/pywal_venv" && \
    "$HOME/.local/pywal_venv/bin/pip" -q install pywal && ok "pywal installé" || \
    warn "pywal non installé — crée le venv manuellement (voir README)"
fi

# Amorçage pywal : kitty inclut ~/.cache/wal/colors-kitty.conf. Sur une machine
# neuve ce fichier n'existe pas encore -> kitty râle au 1er lancement. On génère
# le cache depuis un fond déjà présent, sinon on pose un stub neutre. Dès que
# l'utilisateur lance autowall.sh / Super+Shift+W, tout est régénéré pour de bon.
WAL="$HOME/.local/pywal_venv/bin/wal"
FIRST_WALL="$(find "$HOME/Pictures/wallpaper" -maxdepth 1 -type f \
  \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) 2>/dev/null | head -n1)"
if [ -x "$WAL" ] && [ -n "$FIRST_WALL" ]; then
  say "Amorçage pywal depuis $(basename "$FIRST_WALL")…"
  "$WAL" -q -e -n -s -i "$FIRST_WALL" && ok "cache pywal généré (couleurs kitty)" || \
    warn "amorçage pywal échoué (sera régénéré au 1er Super+Shift+W)"
elif [ ! -f "$HOME/.cache/wal/colors-kitty.conf" ]; then
  mkdir -p "$HOME/.cache/wal"
  cat > "$HOME/.cache/wal/colors-kitty.conf" <<'STUB'
# Stub provisoire — sera écrasé par pywal au 1er changement de fond (Super+Shift+W).
foreground #c5c2c2
background #1a1a1a
cursor     #c5c2c2
STUB
  ok "stub colors-kitty.conf posé (évite le warning kitty au 1er lancement)"
fi

# ----------------------------------------------------------------------------
# 6. Patches du shell Caelestia (code source upstream)
# ----------------------------------------------------------------------------
# Certaines fonctionnalités (lock médaillon=wallpaper, champ mot de passe Wi-Fi
# dans Nexus, compat Qt 6.10) vivent dans le code source de Caelestia, pas dans
# ~/.config. On les réapplique ici si le clone est présent. À REFAIRE après
# chaque mise à jour de Caelestia (voir patches/README.md).
PATCH_DIR="$REPO/patches"
SHELL_SRC="$HOME/.config/quickshell/caelestia-src"
# le dossier peut être exposé via le symlink ~/.config/quickshell/caelestia
[ -d "$SHELL_SRC" ] || SHELL_SRC="$(readlink -f "$HOME/.config/quickshell/caelestia" 2>/dev/null || true)"

if [ -n "${SHELL_SRC:-}" ] && [ -d "$SHELL_SRC/.git" ]; then
  say "Application des patches du shell Caelestia dans $SHELL_SRC…"
  for patch in qt610-compat nexus-wifi-password lock-pfp-wallpaper; do
    pf="$PATCH_DIR/$patch.patch"
    [ -f "$pf" ] || { warn "$patch.patch introuvable"; continue; }
    if git -C "$SHELL_SRC" apply --reverse --check "$pf" >/dev/null 2>&1; then
      ok "$patch (déjà appliqué)"
    elif git -C "$SHELL_SRC" apply --check "$pf" >/dev/null 2>&1; then
      git -C "$SHELL_SRC" apply "$pf" && ok "$patch appliqué"
    elif git -C "$SHELL_SRC" apply --3way "$pf" >/dev/null 2>&1; then
      ok "$patch appliqué (fusion --3way)"
    else
      warn "$patch n'a pas pu être appliqué (upstream a divergé → voir patches/README.md)"
    fi
  done
  say "Pense à relancer le shell Caelestia pour charger les patches."
else
  warn "Shell Caelestia non trouvé ($HOME/.config/quickshell/caelestia-src)."
  warn "Installe Caelestia (voir ci-dessous) puis relance ./install.sh pour appliquer les patches."
fi

cat <<EOF

$(ok "Dotfiles posés.")

Sauvegarde de ton ancienne config : $BACKUP

ÉTAPES MANUELLES RESTANTES (pas dans les dépôts apt de Kali) :
  • Caelestia shell + CLI  → https://github.com/caelestia-dots/shell
      (puis relance ./install.sh pour appliquer les patches/ du shell)
  • Quickshell (requis par Caelestia)
  • (option) Hyprglass      → effet « verre » ; activé seulement si
                              ~/.config/caelestia/hyprglass.enable existe
  • Polices : Maple Mono NF, JetBrains Mono NF, Google Sans Flex
  • Thème icônes candy-icons, curseur sweet-cursors (sinon Adwaita par défaut)
  • starship (prompt)       → curl -sS https://starship.rs/install.sh | sh

Ajoute ensuite tes fonds d'écran dans ~/Pictures/wallpaper puis Super+Shift+W.
Détails complets dans le README.md.
EOF
