#!/bin/bash
# Run inside a disposable OrbStack guest. Each job owns a private profile.
set -euo pipefail
[ -f /.dockerenv ] && [ -f /etc/hg-versions ] && [ -x /runtime/black-core ] || {
  echo "Use a Black OrbStack guest with BLACK_ORB_RUNTIME set." >&2
  exit 64
}
cd /project
export POKEPORT_BACKGROUND=1 SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null
export POKEPORT_BLACK_RUNTIME=/runtime BLACK_ROM=/rom/heartgold.nds
export BLACK_TEST_SAVE=/in/black.sav BLACK_QA_ROOT=/out
if [ "$#" -eq 0 ]; then
  # A batch gives each container a read-only input directory. Only a
  # whitelisted test name, never a shell command, can come from that file.
  read -r mode scenario < /in/scenario
else
  mode=$1 scenario=$2
fi
[[ "$scenario" =~ ^[a-z0-9_]+$ ]] || exit 64
echo "Black guest $mode $scenario"
# Some scenarios check the profile family before any input that can
# change a save. Keep those checks in place in both copies of a pair.
case "$scenario" in
  skins) family=entralink-skins ;;
  single_hall_of_fame) family=hof ;;
  single_intro*|mod_api) family=single-intro ;;
  single_mail) family=mail ;;
  single_recorder) family=subway ;;
  dream*|entralink*|musical*|subway*|transfer*) family=${scenario%%_*} ;;
  *) family=controls ;;
esac
player="$family-guest"
if [ -f /in/capture ]; then
  read -r BLACK_CAPTURE < /in/capture
  [[ "$BLACK_CAPTURE" =~ ^[A-Za-z0-9_-]+$ ]] || exit 64
  export BLACK_CAPTURE BLACK_INTRO_REVIEW="$BLACK_CAPTURE" BLACK_SINGLE_SHOT="$BLACK_CAPTURE"
fi
case "$mode" in
  compare)
    # Each guest runs the same save twice with separate private profiles.
    # Keep one original frame in tmpfs for the numeric comparison.
    case "$scenario" in
      command) test_name=reference; reference=battle; export BLACK_CHALLENGE=1 ;;
      dex) test_name=dex; reference=dex ;;
      *) exit 64 ;;
    esac
    mkdir -p "/out/$player/saves"
    cp "$BLACK_TEST_SAVE" "/out/$player/saves/pokeblack.sav"
    BLACK_COMPARE_SCENE="$scenario" python3 scripts/heartgold-orb/black_continue.py "$reference"
    export BLACK_REFERENCE=/tmp/black-reference.rgba BLACK_CONTINUE=1
    test -s "$BLACK_REFERENCE"
    luajit tests/black/play.lua "$player" "tests/black/$test_name.lua"
    ;;
  unit)
    luajit "tests/engine/$scenario.lua"
    ;;
  pair|spin)
    player="$family-one"
    export BLACK_CONTINUE=1 BLACK_PARTNER="$family-two"
    mkdir -p "/out/$player/saves" "/out/$BLACK_PARTNER/saves"
    cp "$BLACK_TEST_SAVE" "/out/$player/saves/pokeblack.sav"
    cp /in/partner.sav "/out/$BLACK_PARTNER/saves/pokeblack.sav"
    if [ "$mode" = spin ]; then export BLACK_UNION_SPIN=1; fi
    # Keep diagnostic flags out of player sessions. The transport launches
    # workers with a fresh environment even inside this disposable guest.
    if [ "$scenario" = ir_changeover ] || [ "$scenario" = xtransceiver ]; then
      if [ "$scenario" = ir_changeover ]; then export BLACK_IR_DELAY=80; fi
      mkdir -p /tmp/radio
      ln -s /runtime/libblack.so /tmp/radio/libblack.so
      printf '%s\n' '#!/bin/sh' 'export EIDOS_WM_LOG=1' 'exec /runtime/black-core "$@"' > /tmp/radio/black-core
      chmod 700 /tmp/radio/black-core
      export POKEPORT_BLACK_RUNTIME=/tmp/radio
    fi
    luajit tests/black/play.lua "$player" "tests/black/$scenario.lua"
    if [ "$scenario" = ir_changeover ] || [ "$scenario" = xtransceiver ]; then
      grep -hE 'skipped late SetLifeTime|disband before local disconnect' "/out/$player/runtime.log" "/out/$BLACK_PARTNER/runtime.log" ||
        echo 'No late replies or early disbands observed'
    fi
    ;;
  love|intro|skins)
    export POKEPORT_GAME=black POKEPORT_VERSION=black POKEPORT_IDENTITY=black-test-orb
    export POKEPORT_DRIVER="/project/tests/drivers/$scenario.lua" POKEPORT_IMPORT_ROM="$BLACK_ROM"
    case "$scenario" in
      black_native_controls|black_native_dream)
        export POKEPORT_IDENTITY="black-test-${scenario#black_native_}-orb" ;;
    esac
    if [ "$mode" = intro ]; then
      export POKEPORT_DRIVER="/project/tests/black/$scenario.lua"
      export POKEPORT_IDENTITY=black-test-single-intro-orb
    elif [ "$mode" = skins ]; then
      export POKEPORT_DRIVER="/project/tests/black/$scenario.lua"
      export BLACK_FIXTURE=/project/tests/black/skins_fixture.lua POKEPORT_IDENTITY=black-test-skins-orb
    fi
    test -f "$POKEPORT_DRIVER"
    game=/project
    if [ -f /game/Black-Unova.love ]; then game=/game/Black-Unova.love; fi
    if [ -n "${BLACK_CAPTURE:-}" ]; then export BLACK_FRAMES=/out; fi
    trap 'log="$HOME/.local/share/love/$POKEPORT_IDENTITY/saves/black/full/session.log"; if [ -f "$log" ]; then cp "$log" /out/session.log; fi' EXIT
    love "$game" --game=black --rom="$BLACK_ROM"
    if [ "$scenario" = black_native_recorder ]; then
      # Reopen the private profile with the dedicated shortcut's override.
      POKEPORT_BLACK_DUAL=1 love "$game" --game=black --rom="$BLACK_ROM"
    fi
    ;;
  fresh|continue|decline|accept)
    if [ "$mode" != fresh ]; then
      mkdir -p "/out/$player/saves"
      cp "$BLACK_TEST_SAVE" "/out/$player/saves/pokeblack.sav"
      if [ "$mode" = continue ]; then
        export BLACK_CONTINUE=1
      else
        [ "$scenario" = transfer_receive ] || exit 64
        export BLACK_TRANSFER_TEST="$mode"
      fi
    fi
    luajit tests/black/play.lua "$player" "tests/black/$scenario.lua"
    ;;
  *) exit 64 ;;
esac
