#!/usr/bin/env bash
# XBPM for Salesforce installer for macOS and Linux (Windows: install.cmd or install.ps1).
#
# Asks for what it needs, signs in to the org if the alias is new, deploys a copy of the project with your XBPM
# address (the files in this folder stay as they are), runs the XBPM Apex tests, gives the permission set
# XBPM User to you (and to the users you name) and prints the callback address to enter in XBPM.
#
#   ./install.sh
#   ./install.sh --url https://xbpm.firma.pl --org prod --users anna@firma.pl,jan@firma.pl
#   ./install.sh --url https://xbpm.firma.pl --org prod --check-only
#
# Options: --url, --org, --sandbox, --users, --check-only, --no-browser
set -u

ROOT="$(cd "$(dirname "$0")" && pwd)"
PLACEHOLDER="https://xbpm.example.com"
XBPM_URL=""
TARGET_ORG=""
SANDBOX=""
USERS=""
CHECK_ONLY=0
NO_BROWSER=0

while [ $# -gt 0 ]; do
  case "$1" in
    --url) XBPM_URL="${2:-}"; shift 2 ;;
    --org) TARGET_ORG="${2:-}"; shift 2 ;;
    --sandbox) SANDBOX=1; shift ;;
    --users) USERS="${2:-}"; shift 2 ;;
    --check-only) CHECK_ONLY=1; shift ;;
    --no-browser) NO_BROWSER=1; shift ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1 (see --help)"; exit 1 ;;
  esac
done

step() { printf '\n\033[36m==> %s\033[0m\n' "$1"; }
warn() { printf '    \033[33m! %s\033[0m\n' "$1"; }
fail() { printf '\n\033[31mXBPM install stopped: %s\033[0m\n' "$1"; exit 1; }
# a field of sf --json output, without needing jq
json_field() { grep -o "\"$1\": *\"[^\"]*\"" | head -n 1 | sed 's/.*: *"\(.*\)"/\1/'; }

printf '\033[32mXBPM for Salesforce - installer\033[0m\n'

# 1. sf CLI
command -v sf >/dev/null 2>&1 ||
  fail "the Salesforce CLI (sf) is not on PATH. Install it from https://developer.salesforce.com/tools/salesforcecli"

# 2. XBPM address (it goes into metadata XML, so only plain URL characters pass)
while :; do
  [ -n "$XBPM_URL" ] || read -r -p "Public XBPM address (https://...): " XBPM_URL
  XBPM_URL="$(printf '%s' "$XBPM_URL" | tr -d '[:space:]')"
  XBPM_URL="${XBPM_URL%/}"
  if printf '%s' "$XBPM_URL" | grep -Eq '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$' &&
    [ "$XBPM_URL" != "$PLACEHOLDER" ]; then
    break
  fi
  warn "Enter the public HTTPS address of XBPM, for example https://xbpm.firma.pl"
  XBPM_URL=""
done

# 3. org
[ -n "$TARGET_ORG" ] || read -r -p "Org alias for sf (a new name signs you in to Salesforce): " TARGET_ORG
[ -n "$TARGET_ORG" ] || fail "an org alias is needed."
ORG_JSON="$(sf org display --target-org "$TARGET_ORG" --json 2>/dev/null)"
if ! printf '%s' "$ORG_JSON" | grep -q '"status": *0'; then
  step "Signing in to Salesforce as '$TARGET_ORG' (a browser window opens)"
  if [ -z "$SANDBOX" ]; then
    read -r -p "Is it a sandbox? (y/N): " answer
    case "$answer" in [yYtT]*) SANDBOX=1 ;; *) SANDBOX=0 ;; esac
  fi
  if [ "$SANDBOX" = 1 ]; then
    sf org login web --alias "$TARGET_ORG" --instance-url https://test.salesforce.com || fail "the sign in to Salesforce did not finish."
  else
    sf org login web --alias "$TARGET_ORG" || fail "the sign in to Salesforce did not finish."
  fi
  ORG_JSON="$(sf org display --target-org "$TARGET_ORG" --json 2>/dev/null)"
fi
INSTANCE_URL="$(printf '%s' "$ORG_JSON" | json_field instanceUrl)"
INSTANCE_URL="${INSTANCE_URL%/}"
USERNAME="$(printf '%s' "$ORG_JSON" | json_field username)"
[ -n "$USERNAME" ] || USERNAME="$TARGET_ORG"
echo "    Org: $INSTANCE_URL ($USERNAME)"

# 4. a copy of the project with the XBPM address
step "Preparing the package for $XBPM_URL"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/xbpm-salesforce-XXXXXX")" || fail "no temporary folder."
trap 'rm -rf "$WORK"' EXIT
cp -R "$ROOT/force-app" "$ROOT/translations-pl" "$ROOT/sfdx-project.json" "$ROOT/.forceignore" "$WORK/"
grep -rl --include='*.xml' "$PLACEHOLDER" "$WORK/force-app" | while read -r file; do
  sed "s#$PLACEHOLDER#$XBPM_URL#g" "$file" >"$file.new" && mv "$file.new" "$file"
  echo "    $(basename "$file")"
done
cd "$WORK" || fail "no temporary folder."

# 5. deploy
VERB=start
[ "$CHECK_ONLY" = 1 ] && VERB=validate
step "Deploying to $TARGET_ORG (with the XBPM Apex tests, this takes a few minutes)"
sf project deploy "$VERB" --source-dir force-app --target-org "$TARGET_ORG" --wait 30 \
  --test-level RunSpecifiedTests --tests XbpmClientTest --tests XbpmLauncherControllerTest ||
  fail "the deploy failed, see the errors above. Nothing was changed in the org."
if [ "$CHECK_ONLY" = 1 ]; then
  printf '\n\033[32mCheck passed. Run again without --check-only to install.\033[0m\n'
  exit 0
fi

# 6. Polish labels: they need Polish turned on in Translation Workbench, so a failure here is only a warning
step "Polish labels"
if sf project deploy start --source-dir translations-pl --target-org "$TARGET_ORG" --wait 10 >/dev/null 2>&1; then
  echo "    done"
else
  warn "skipped: turn on Polish in Setup > Translation Workbench > Translation Language Settings and run the installer again."
fi
cd "$ROOT" || true

# 7. permission set
step "Permission set XBPM User"
for user in "$USERNAME" $(printf '%s' "$USERS" | tr ',;' '  '); do
  out="$(sf org assign permset --name XBPM_User --target-org "$TARGET_ORG" --on-behalf-of "$user" --json 2>/dev/null)"
  if printf '%s' "$out" | grep -q '"failures": *\[\]'; then
    echo "    $user"
  elif printf '%s' "$out" | grep -q 'Duplicate'; then
    echo "    $user (already had it)"
  else
    warn "$user: not assigned $(printf '%s' "$out" | json_field message)"
  fi
done

# 8. what is left in XBPM and for each user
cat <<EOF

$(printf '\033[32mXBPM is installed in Salesforce.\033[0m')

Now in XBPM (Settings > System > External apps):
  1. Turn on the external API and the Salesforce channel.
  2. Enter the callback address of the xbpm-salesforce client:
       $INSTANCE_URL/services/authcallback/XBPM
  3. In each process for Salesforce tick 'Available in: Salesforce'.

Then every user signs in to XBPM once: Settings > External Credentials > XBPM > Allow access.
Other users need the permission set XBPM User (run again with --users, or Setup > Permission Sets).
EOF

if [ "$NO_BROWSER" = 0 ]; then
  echo
  read -r -p "Press Enter when XBPM has the callback address to open the sign in page (or type n to finish): " answer
  case "$answer" in
    [nN]*) ;;
    *) sf org open --target-org "$TARGET_ORG" --path "/lightning/settings/personal/ExternalCredentials/home" ;;
  esac
fi
