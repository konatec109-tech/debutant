#!/usr/bin/env bash
set -euo pipefail

gh label create "bloc-1-socle" --color "0E8A16" --description "Pilotes, Comptes & RBAC" --force
gh label create "bloc-2-devices" --color "1D76DB" --description "OTP, Tokens & Appareils" --force
gh label create "bloc-3-ledger" --color "5319E7" --description "Grand Livre ACID & Concurrence" --force
gh label create "bloc-4-funding" --color "006B75" --description "Topups & Idempotence HTTP" --force
gh label create "bloc-5-crypto" --color "D93F0B" --description "Ed25519, Certificats & CRL" --force
gh label create "bloc-6-offline-payouts" --color "B60205" --description "Sync Hors Ligne, Payouts & Relevés" --force
gh label create "bloc-7-api-admin" --color "FBCA04" --description "API Mobile, Admin & Audit" --force
gh label create "bloc-8-systems-rust" --color "1B1F23" --description "ETS, Chaos, Vecteurs & Rust NIF" --force


i=1 
for file in $(ls DOCS/*.md | sort); do
title=$(head -n 1 "$file" | sed 's/^#* *//')

  if [ "$i" -le 6 ]; then label="bloc-1-socle"
  elif [ "$i" -le 12 ]; then label="bloc-2-devices"
  elif [ "$i" -le 18 ]; then label="bloc-3-ledger"
  elif [ "$i" -le 24 ]; then label="bloc-4-funding"
  elif [ "$i" -le 30 ]; then label="bloc-5-crypto"
  elif [ "$i" -le 36 ]; then label="bloc-6-offline-payouts"
  elif [ "$i" -le 50 ]; then label="bloc-7-api-admin"
  else label="bloc-8-systems-rust"
  fi
  echo "Publication de [$i/60] : $title ($file)"
  gh issue create --title "$title" --body-file "$file" --label "$label"
  sleep 1
  i=$((i + 1))
done
echo "✅ Les 60 fichiers de docs/ sont maintenant sur GitHub !"
