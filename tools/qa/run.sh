#!/usr/bin/env bash
# Linux host QA; exits 0 complete/pass, 1 test failure, 2 incomplete.
set -uo pipefail

if [[ ${1:-} == --worker ]]; then
  shift
  mode=$1; project=$2; run=$3
  godot=${QA_GODOT:-godot}
  step=0
  stop_incomplete() { printf 'INCOMPLETE %s\n' "$*"; exit 2; }
  require_script() { [[ -r "$project/$1" ]] || stop_incomplete "Missing test script: $1"; }
  has_graphics() { [[ -n ${DISPLAY:-} ]] || command -v xvfb-run >/dev/null 2>&1; }
  # Each ordinary test gets its own user://. A named multi-process phase set deliberately shares one.
  godot_step() {
    local label=$1 profile=$2 style=$3 script=$4
    shift 4
    require_script "$script"
    if [[ $style == native ]] && ! has_graphics; then
      stop_incomplete "Desktop graphics required for $label (set DISPLAY or install xvfb-run). No native test was passed."
    fi
    step=$((step+1))
    local slot="$run/profiles/$profile" logfile="$run/$step-$label.log"
    mkdir -p "$slot"/{config,data,cache,tmp} || stop_incomplete "Cannot create isolated saves for $label"
    printf 'START %02d %s (%s)\n' "$step" "$label" "$style"
    local rc=0
    local -a command=("$godot" --path "$project" --audio-driver Dummy --script "res://$script")
    if [[ $style == headless ]]; then command=( "$godot" --headless "${command[@]:1}" ); fi
    if [[ $style == native && -z ${DISPLAY:-} ]]; then command=( xvfb-run -a "${command[@]}" ); fi
    env XDG_DATA_HOME="$slot/data" XDG_CONFIG_HOME="$slot/config" XDG_CACHE_HOME="$slot/cache" TMPDIR="$slot/tmp" \
      "${command[@]}" -- "$@" >"$logfile" 2>&1 || rc=$?
    if ((rc!=0)); then
      printf 'FAIL %s (exit %s; later steps not run)\n' "$label" "$rc"
      tail -35 "$logfile"
      exit 1
    fi
    if grep -Eq 'SCRIPT ERROR:|^ERROR: Failed to load script' "$logfile"; then
      printf 'FAIL %s (unhandled script error; later steps not run)\n' "$label"
      tail -35 "$logfile"
      exit 1
    fi
    printf 'PASS %s\n' "$label"
  }
  preflight() {
    printf 'START preflight\n'
    command -v python3 >/dev/null 2>&1 || stop_incomplete "python3 unavailable"
    python3 - "$project" <<'PY'
import json, pathlib, sys
p=pathlib.Path(sys.argv[1])
try:
    project=(p/'project.godot').read_text()
    assert 'run/main_scene=' in project, 'main scene contract missing'
    assert (p/'src/ui/main.tscn').is_file(), 'main scene missing'
    for f,k in [('data/worlds/campaign.json','worlds'),('data/buildings/campaign.json','buildings'),('calibration/manifest.json','records')]:
        data=json.loads((p/f).read_text())
        assert isinstance(data.get(k),list) and len(data[k])>0, f'{f} has no {k}'
    worlds=json.loads((p/'data/worlds/campaign.json').read_text())['worlds']
    assert [w.get('id') for w in worlds] == ['world_%02d'%i for i in range(1,41)], 'existing 40-world catalogue IDs do not match'
except (OSError, ValueError, TypeError, KeyError, AssertionError) as e:
    print('FAIL preflight: '+str(e)); sys.exit(1)
PY
    local rc=$?
    ((rc == 0)) || exit 1
    printf 'PASS preflight\n'
  }
  rules() {
    godot_step progression-boundaries progression-boundaries headless tests/fixtures/world/test_progression_boundaries.gd
    godot_step campaign-rules campaign-rules headless tests/fixtures/world/test_campaign_progression.gd
    godot_step rivals-pure rivals-pure headless tests/unit/test_a4_rivals.gd
    godot_step content-pure content-pure headless tests/unit/test_a5_content.gd
  }
  saves() {
    godot_step store-receipts store-receipts headless tests/unit/core_deferred.gd
    godot_step save-checked-encode save-checked-encode headless tests/unit/save_checked_encode.gd
    if [[ -r "$project/tests/unit/store_offline_reentry.gd" ]]; then
      godot_step offline-reentry offline-reentry headless tests/unit/store_offline_reentry.gd
    else
      printf 'NOTE optional new re-entry fixture not present in this checkout; not run\n'
    fi
    for phase in seed resume recover; do
      godot_step "recovery-$phase" recovery headless tests/integration/core_process_recovery.gd "$phase"
    done
  }
  controls() {
    mkdir -p "$run/claim360" "$run/native" || stop_incomplete "Cannot create capture directory"
    godot_step native-control-flow native-control-flow native tests/calibration/native_flow_recheck.gd "$run/native"
    godot_step portrait-nav-360 portrait-nav native tests/calibration/portrait_navigation_layout.gd 360 780
    godot_step active-claim-360 active-claim-360 native tests/calibration/world_full_bleed_native.gd "$run/claim360" 360 1.0
    godot_step machine-rules-pointer machine-rules-pointer native tests/calibration/machine_rules_pointer.gd 360 1.0 "$run/machine-rules-360.png"
    mkdir -p "$run/rivals-filter-320" || stop_incomplete "Cannot create rival capture directory"
    godot_step rivals-filter-pointer rivals-filter-pointer native tests/calibration/rivals_filter_pointer.gd 320 1.8 "$run/rivals-filter-320" after
  }
  optional() {
    local label=$1 script=$2
    if [[ -r "$project/$script" ]]; then
      godot_step "$label" "$label" headless "$script"
    else
      printf 'NOTE optional %s fixture not present in this checkout; not run\n' "$label"
    fi
  }
  cross_domain() {
    godot_step rivalry-store rivalry-store headless tests/integration/rival_store_i4.gd
    godot_step collections-store collections-store headless tests/integration/test_a5_content_store.gd
    godot_step companion-recycle-store companion-recycle-store headless tests/integration/companion_recycle_store.gd
    godot_step spin-reserve-credited spin-reserve-credited headless tests/integration/spin_reserve_credit_store.gd
    godot_step progression-store progression-store headless tests/integration/a3_progression_extra.gd
    godot_step campaign-chapter-one campaign-chapter-one headless tests/integration/campaign_store_deferred.gd 5 --no-enter-next
    optional slot-disclosure tests/unit/slots_disclosure.gd
    optional archived-missions tests/unit/test_archived_mission_priority.gd
    optional mission-remainder tests/integration/mission_remainder_store.gd
  }
  regression() {
    saves
    controls
    cross_domain
    mkdir -p "$run/claim320" "$run/claim412-180" || stop_incomplete "Cannot create capture directories"
    godot_step active-claim-320 active-claim-320 native tests/calibration/world_full_bleed_native.gd "$run/claim320" 320 1.0
    godot_step active-claim-large-text active-claim-large-text native tests/calibration/world_full_bleed_native.gd "$run/claim412-180" 412 1.8
    for claim in full partial cap; do
      godot_step "jackpot-claim-$claim" "jackpot-claim-$claim" native tests/calibration/jackpot_claim_pointer.gd "$claim"
    done
    godot_step world-motif-names world-motif-names native tests/calibration/world_motif_names.gd 320 780
    for onboarding in skip finish; do
      godot_step "onboarding-back-$onboarding" "onboarding-back-$onboarding" native tests/calibration/onboarding_back_pointer.gd "$onboarding"
    done
    godot_step world-completion-confirmation world-completion-confirmation native tests/calibration/world_completion_notice_native.gd 320 1.8
    godot_step companion-upgrade-prerequisites companion-upgrade-prerequisites native tests/calibration/companion_upgrade_prerequisites.gd
    godot_step paid-spin-wallet-cap paid-spin-wallet-cap native tests/calibration/paid_spin_wallet_cap_native.gd 320 1.8
    godot_step update-fixtures update-fixtures headless tests/calibration/github_update_qa.gd
  }
  full_audit() {
    local audit="tests/calibration/world20_art_audit.py"
    require_script "$audit"
    python3 -c 'from PIL import Image' >/dev/null 2>&1 || stop_incomplete "Pillow unavailable for required exact art inventory"
    step=$((step+1))
    printf 'START %02d art-inventory-to-25 (static)\n' "$step"
    if ! python3 "$project/$audit" "$project" --through 25 --out "$run/art-inventory" >"$run/$step-art-inventory-to-25.log" 2>&1; then
      printf 'FAIL exact art inventory (later steps not run)\n'
      tail -35 "$run/$step-art-inventory-to-25.log"
      exit 1
    fi
    [[ -s "$run/art-inventory/inventory.csv" ]] || stop_incomplete "Static audit did not produce a receipt"
    printf 'PASS art-inventory-to-25\n'
  }
  preflight
  if [[ $mode != 3 ]]; then
    command -v "$godot" >/dev/null 2>&1 || stop_incomplete "Godot not found (set QA_GODOT)"
    [[ -d "$project/.godot/imported" ]] || stop_incomplete "Godot resources not imported; import this checkout before QA"
  fi
  case $mode in
    3) ;;
    15) rules;;
    30) saves;;
    45) controls;;
    90) rules; saves; cross_domain;;
    180) rules; regression;;
    full)
      rules; regression
      mkdir -p "$run/campaign-art"
      full_audit
      inventory="$run/art-inventory/inventory.csv"
      godot_step campaign-art-to-25 campaign-art native tests/calibration/campaign_art_runtime.gd play "$run/campaign-art" 25 "$inventory"
      godot_step campaign-art-restart campaign-art native tests/calibration/campaign_art_runtime.gd restart "$run/campaign-art" 25 "$inventory"
      ;;
    *) exit 2;;
  esac
  printf 'COMPLETE %s timed QA: %s selected steps plus preflight\n' "$mode" "$step"
  exit 0
fi

mode=${1:-}
case $mode in 3|15|30|45|90|180|full) ;; *)
  echo "Usage: $0 {3|15|30|45|90|180|full} [Godot project path]" >&2; exit 2;;
esac
# Never run Godot with redirected XDG paths on a platform where those paths are ignored.
[[ $(uname -s) == Linux ]] || { echo 'INCOMPLETE Linux host required for isolated saves' >&2; exit 2; }
project=${2:-$(cd "$(dirname "$0")/../.." && pwd)}
project=$(cd "$project" 2>/dev/null && pwd) || { echo 'INCOMPLETE project folder not found' >&2; exit 2; }
out=${QA_LOG_DIR:-${TMPDIR:-/tmp}}
mkdir -p "$out" || { echo 'INCOMPLETE cannot create QA log directory' >&2; exit 2; }
out=$(cd "$out" && pwd) || { echo "INCOMPLETE log path unavailable" >&2; exit 2; }
run=$(mktemp -d "$out/looted-qa-$mode.XXXXXX") || { echo 'INCOMPLETE cannot allocate QA run' >&2; exit 2; }
script=$(realpath "$0")
printf 'Looted: Havoc QA %s | logs %s\n' "$mode" "$run"
start=$SECONDS; rc=0
if [[ $mode == full ]]; then
  bash "$script" --worker "$mode" "$project" "$run" > >(tee "$run/runner.log") 2>&1 || rc=$?
else
  command -v timeout >/dev/null 2>&1 || { echo 'INCOMPLETE GNU timeout not available' >&2; exit 2; }
  timeout --signal=KILL "${mode}s" bash "$script" --worker "$mode" "$project" "$run" > >(tee "$run/runner.log") 2>&1 || rc=$?
fi
case $rc in
  0) printf 'RESULT PASS (%ss)\n' "$((SECONDS-start))";;
  124|137) printf 'RESULT INCOMPLETE: %ss budget reached; unfinished steps not passed. See %s\n' "$mode" "$run"; rc=2;;
  2) printf 'RESULT INCOMPLETE (%ss)\n' "$((SECONDS-start))";;
  *) printf 'RESULT FAIL (%ss)\n' "$((SECONDS-start))"; rc=1;;
esac
exit "$rc"
