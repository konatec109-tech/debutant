#!/usr/bin/env bash
set -euo pipefail

# 1. Création des labels par bloc
gh label create "bloc-1-socle" --color "0E8A16" --description "Pilotes, Comptes & RBAC" --force
gh label create "bloc-2-devices" --color "1D76DB" --description "OTP, Tokens & Appareils" --force
gh label create "bloc-3-ledger" --color "5319E7" --description "Grand Livre ACID & Concurrence" --force
gh label create "bloc-4-funding" --color "006B75" --description "Topups & Idempotence HTTP" --force
gh label create "bloc-5-crypto" --color "D93F0B" --description "Ed25519, Certificats & CRL" --force
gh label create "bloc-6-offline-payouts" --color "B60205" --description "Sync Hors Ligne, Payouts & Relevés" --force
gh label create "bloc-7-api-admin" --color "FBCA04" --description "API Mobile, Admin & Audit" --force
gh label create "bloc-8-systems-rust" --color "1B1F23" --description "ETS, Chaos, Vecteurs & Rust NIF" --force

# 2. Découpage automatique de ROADMAP.md par section "# BE-" ou "## Tâche #"
awk '
/^# BE-[0-9]+/ || /^## Tâche #[0-9]+/ {
  if (file != "") close(file)
  count++
  file = sprintf("/tmp/kpay_task_%02d.md", count)
  title = $0
  sub(/^#+ /, "", title)
  print title > "/tmp/kpay_titles.txt"
  next
}
{
  if (file != "") print $0 > file
}
' ROADMAP.md

# 3. Publication sur GitHub
i=1
while IFS= read -r title; do
  task_file=$(printf "/tmp/kpay_task_%02d.md" "$i")
  if [ "$i" -le 6 ]; then label="bloc-1-socle"
  elif [ "$i" -le 12 ]; then label="bloc-2-devices"
  elif [ "$i" -le 18 ]; then label="bloc-3-ledger"
  elif [ "$i" -le 24 ]; then label="bloc-4-funding"
  elif [ "$i" -le 30 ]; then label="bloc-5-crypto"
  elif [ "$i" -le 36 ]; then label="bloc-6-offline-payouts"
  elif [ "$i" -le 50 ]; then label="bloc-7-api-admin"
  else label="bloc-8-systems-rust"
  fi

  echo "Création de l'issue #$i : $title [$label]"
  gh issue create --title "$title" --body-file "$task_file" --label "$label"
  sleep 1
  i=$((i + 1))
done < /tmp/kpay_titles.txt

rm -f /tmp/kpay_task_*.md /tmp/kpay_titles.txt
echo "✅ Les 60 issues ont été créées sur GitHub !"
