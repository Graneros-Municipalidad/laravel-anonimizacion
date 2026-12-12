#!/usr/bin/env bash
# Test de .github/scripts/guardia-runs-on.sh con workflows de ejemplo.
# Sale 0 si todos los casos dan el resultado esperado.
set -uo pipefail

guardia="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/guardia-runs-on.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fallos=0

caso() { # caso <nombre> <salida-esperada> <contenido-del-workflow> [directorio-extra]
  local nombre="$1" esperado="$2" contenido="$3" extra="${4:-}" dir="$tmp/$1"
  mkdir -p "$dir/.github/workflows"
  if [[ -n "$extra" ]]; then
    mkdir -p "$dir/$extra"
    printf '%s\n' "$contenido" > "$dir/$extra/w.yml"
    printf 'jobs:\n  a:\n    runs-on: ubuntu-latest\n' > "$dir/.github/workflows/ok.yml"
    bash "$guardia" "$dir" "$extra" > /dev/null 2>&1; local real=$?
  else
    printf '%s\n' "$contenido" > "$dir/.github/workflows/w.yml"
    bash "$guardia" "$dir" > /dev/null 2>&1; local real=$?
  fi
  if [[ "$real" == "$esperado" ]]; then echo "ok   $nombre"; else echo "FALLA $nombre (esperado $esperado, salió $real)"; fallos=$((fallos + 1)); fi
}

FORK="(github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository)"

caso regla-actual 0 "jobs:
  a:
    runs-on: \${{ vars.RUNNER_CI == 'xeon' && $FORK && fromJSON('[\"self-hosted\",\"xeon-ci\"]') || 'ubuntu-latest' }}"

caso dependabot-en-una-linea 1 "jobs:
  a:
    runs-on: \${{ (vars.RUNNER_CI == 'xeon' || github.actor == 'dependabot[bot]') && $FORK && fromJSON('[\"self-hosted\",\"xeon-ci\"]') || 'ubuntu-latest' }}"

caso dependabot-triggering-actor 1 "jobs:
  a:
    runs-on: \${{ github.triggering_actor == 'dependabot[bot]' && 'self-hosted' || 'ubuntu-latest' }}"

caso dependabot-en-bloque 1 "jobs:
  a:
    runs-on: >-
      \${{ (vars.RUNNER_CI == 'xeon' ||
      github.actor == 'dependabot[bot]') && $FORK && fromJSON('[\"self-hosted\",\"xeon-ci\"]') || 'ubuntu-latest' }}
    steps:
      - run: true"

caso dependabot-fuera-de-runs-on 0 "jobs:
  a:
    if: github.event.workflow_run.actor.login != 'dependabot[bot]'
    # comentario: las PR de Dependabot usan github.token
    runs-on: ubuntu-latest
    steps:
      - run: echo dependabot"

caso comentario-tras-runs-on 0 "jobs:
  a:
    runs-on: ubuntu-latest
    # Dependabot sigue la misma regla que el resto
    steps:
      - run: true"

caso plantilla-con-dependabot 1 "jobs:
  a:
    runs-on: \${{ github.actor == 'dependabot[bot]' && 'self-hosted' || 'ubuntu-latest' }}" plantillas/wf

mkdir -p "$tmp/vacio"
bash "$guardia" "$tmp/vacio" > /dev/null 2>&1
if [[ $? == 1 ]]; then echo "ok   sin-workflows"; else echo "FALLA sin-workflows"; fallos=$((fallos + 1)); fi

[[ $fallos -eq 0 ]] && echo "guardia-runs-on.test: todos los casos pasan" || echo "guardia-runs-on.test: $fallos casos fallan"
exit $(( fallos > 0 ))
