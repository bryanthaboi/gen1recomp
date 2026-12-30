#!/bin/bash
# Called by black_test.py inside a disposable guest with a private HOME.
set -euo pipefail
[[ -f /.dockerenv && -f /etc/hg-versions && -f "${BLACK_ROM:-}" ]] || exit 64
cd /project
[[ $# == 2 || $# == 3 ]] && [[ $2 =~ ^[a-z0-9_]+$ ]] || exit 64
case "$1:$2" in
  unit:test_black_*) exec luajit "tests/gen5/$2.lua" ;;
  mod:gen5_host|mod:gen5_battle|mod:gen5_storage) exec luajit "tests/modkit/cases/$2.lua" ;;
  love:smoke|love:route|love:music) ;;
  *) echo "Unsupported Black check" >&2; exit 64 ;;
esac
export POKEPORT_BACKGROUND=1 SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null
export POKEPORT_GAME=black POKEPORT_VERSION=black POKEPORT_IDENTITY=black-test-orb
export POKEPORT_DRIVER="/project/tests/drivers/black_$2.lua" POKEPORT_IMPORT_ROM="$BLACK_ROM"
if [[ $# == 3 ]]; then
  [[ $2 != music && $3 =~ ^[a-zA-Z0-9_-]+$ ]] || exit 64
  export BLACK_FRAMES=/out BLACK_CAPTURE="$3"
fi
game=/project
if [[ -f /game/Black-Unova.love ]]; then
  game=/game/Black-Unova.love
  cd /tmp
fi
echo "Black $2 check using $game"
love "$game" --game=black --rom="$BLACK_ROM"
grep -qx "$2" "$HOME/.local/share/love/$POKEPORT_IDENTITY/black-test-complete.txt"
if [[ $# == 3 ]]; then test -s "/out/$3.png"; fi
