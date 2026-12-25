#!/bin/sh
# Made-up papers of a small workshop, to try the office with (docs/using.md, "The office"): one paid invoice, one that is late and
# promised in a mail, one that is late without a word, and one that is not due yet. Their days count from today.
#
#   scripts/example-office.sh DIR     # a folder that is not there yet
set -eu
[ $# -eq 1 ] && [ ! -e "$1" ] || { echo "usage: $0 DIR, which is not there yet" >&2; exit 1; }
mkdir -p "$1"
day() { date -d "$1 days" +%F; }
cat > "$1/invoices.csv" <<CSV
Invoice No,Customer,Issued,Amount
INV-101,Bell Joinery,$(day -120),900
INV-102,Bell Joinery,$(day -45),1840
INV-103,Cole Roofing,$(day -38),620
INV-104,Dean Gardens,$(day -6),310
CSV
cat > "$1/payments.csv" <<CSV
Payment ID,Invoice No,Date,Amount
P-1,INV-101,$(day -104),900
CSV
cat > "$1/ada.eml" <<MAIL
From: Ada Bell <ada@bell.example>
To: office@workshop.example
Date: $(LC_ALL=C date -R -d '-2 days')
Subject: INV-102

Hello, sorry for the delay with INV-102. Our bank had a problem. You will have the money on $(LC_ALL=C date -d '+5 days' '+%-d %B %Y').

Ada
MAIL
cat > "$1/tom.eml" <<MAIL
From: Tom Cole <tom@cole.example>
To: office@workshop.example
Date: $(LC_ALL=C date -R -d '-36 days')
Subject: INV-103

INV-103 arrived, thank you. The roof looks great.

Tom
MAIL
echo "$1 has two tables and two mails"
