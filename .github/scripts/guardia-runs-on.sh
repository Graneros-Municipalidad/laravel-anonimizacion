#!/usr/bin/env bash
# Guardia de runners: ningún `runs-on` puede elegir runner según el actor
# Dependabot (ni `github.actor`, ni `triggering_actor`, ni otra variante).
#
# Por qué: hasta el 2-dic-2026 los workflows mandaban a Dependabot al runner
# self-hosted del Xeon con `|| github.actor == 'dependabot[bot]'`. Con el CI del
# Xeon apagado esos jobs quedaban en cola para siempre y las PR de Dependabot
# no tenían checks. Dependabot sigue la misma regla que el resto (RUNNER_CI).
#
# Uso: guardia-runs-on.sh [raiz] [directorio-extra...]
#   raiz              raíz del repo (por defecto «.»); se revisa raiz/.github/workflows
#   directorio-extra  más carpetas con workflows (p. ej. plantillas), relativas a raiz
# Sale 0 si todo está bien, 1 si hay un hallazgo o no encontró ningún workflow.
set -euo pipefail

raiz="${1:-.}"
[[ $# -gt 0 ]] && shift
dirs=("$raiz/.github/workflows")
for extra in "$@"; do dirs+=("$raiz/$extra"); done

fallo=0
revisados=0
while IFS= read -r -d '' archivo; do
  revisados=$((revisados + 1))
  # Junta cada `runs-on` con sus líneas de continuación (más indentadas) y
  # revisa el valor completo, así también cubre escalares de bloque y listas.
  awk -v archivo="$archivo" '
    function sangria(linea) { match(linea, /[^ ]/); return RSTART }
    function revisar() {
      if (valor == "") return
      if (tolower(valor) ~ /dependabot/) {
        printf "%s:%d: runs-on elige runner según Dependabot\n", archivo, inicio
        malo = 1
      }
      valor = ""
    }
    /^[ ]*runs-on:/ { revisar(); valor = $0; inicio = NR; nivel = sangria($0); next }
    valor != "" {
      if ($0 ~ /^[ ]*$/ || $0 ~ /^[ ]*#/ || sangria($0) > nivel) { if ($0 !~ /^[ ]*#/) valor = valor " " $0; next }
      revisar()
    }
    END { revisar(); exit malo }
  ' "$archivo" || fallo=1
done < <(find "${dirs[@]}" -type f \( -name '*.yml' -o -name '*.yaml' \) -print0 2>/dev/null)

if [[ $revisados -eq 0 ]]; then
  echo "guardia-runs-on: no encontré workflows en: ${dirs[*]}" >&2
  exit 1
fi
if [[ $fallo -ne 0 ]]; then
  echo "guardia-runs-on: Dependabot debe seguir la misma regla que el resto (vars.RUNNER_CI)." >&2
  exit 1
fi
echo "guardia-runs-on: ${revisados} workflows revisados, sin hallazgos."
