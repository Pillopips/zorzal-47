# Relanza las pruebas si GitHub no tenía Macs libres
R=Pillopips/zorzal-47; B=${1:-dev}
for i in $(seq 1 110); do
  for w in prueba.yml mac.yml; do
    l=$(gh api "repos/$R/actions/workflows/$w/runs?branch=$B&per_page=1" --jq '.workflow_runs[0]|[.id,.status,.conclusion]|@tsv'); set -- $l
    if [ "$2" = completed ] && [ "$3" != success ]; then n=$(gh api repos/$R/actions/runs/$1/jobs --jq '[.jobs[].steps[]?]|length'); if [ "$n" = 0 ]; then echo "$(date -u +%T) relanzo $w"; gh workflow run $w --ref $B -R $R >/dev/null; sleep 20; fi; fi
    [ "$w" = prueba.yml ] && P="$2 $3" || M="$2 $3"
  done
  echo "$(date -u +%T) prueba: $P · mac: $M"; case "$P$M" in *completed*completed*) [ "$n" != 0 ] && exit 0;; esac
  sleep 60
done
