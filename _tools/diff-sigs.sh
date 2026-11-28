#!/bin/bash
# diff-sigs.sh — сравнение двух выгрузок SigDump между инстансами.
#
# Отвечает на вопрос, который при переходе на новый инстанс (Surv11) будет
# главным: что добавилось, что исчезло и что поменялось.
#
# Сравнение идёт по имени класса периферии (fqcn), а не по тексту файла:
# в выгрузке между версиями мода съезжает порядок, и обычный diff утонет в
# перестановках.
#
# Три уровня:
#   1. периферия есть только в A / только в B  (по fqcn)
#   2. периферия есть в обоих, но sha1 класса разный  (значит код изменился)
#   3. для изменившихся — построчный diff сигнатур (что именно поменялось)
#
# Использование:
#   ./diff-sigs.sh <A.txt> <B.txt> [--signatures]
#
# --signatures печатает построчный diff для каждого изменённого класса.

set -u

A="${1:-}"; B="${2:-}"; SHOW_SIGS="${3:-}"

if [ -z "$A" ] || [ -z "$B" ]; then
    echo "usage: $0 <A.txt> <B.txt> [--signatures]" >&2
    exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# -- CLASS <fqcn> <sha1>  ->  fqcn sha1
index() {
    awk '/^-- CLASS /{ print $3, $4 }' "$1" | sort
}

index "$A" > "$TMP/a.idx"
index "$B" > "$TMP/b.idx"

cut -d' ' -f1 "$TMP/a.idx" | sort > "$TMP/a.names"
cut -d' ' -f1 "$TMP/b.idx" | sort > "$TMP/b.names"

only_a=$(comm -23 "$TMP/a.names" "$TMP/b.names")
only_b=$(comm -13 "$TMP/a.names" "$TMP/b.names")

echo "=== только в A ($A)"
if [ -z "$only_a" ]; then echo "  (нет)"; else echo "$only_a" | sed 's/^/  /'; fi

echo
echo "=== только в B ($B)"
if [ -z "$only_b" ]; then echo "  (нет)"; else echo "$only_b" | sed 's/^/  /'; fi

echo
echo "=== класс есть в обоих, код изменился"
changed=""
while read -r fqcn sha; do
    other=$(grep -m1 "^$fqcn " "$TMP/b.idx" | cut -d' ' -f2)
    if [ -n "$other" ] && [ "$other" != "$sha" ]; then
        changed="$changed$fqcn"$'\n'
        echo "  $fqcn"
    fi
done < "$TMP/a.idx"

if [ -z "$changed" ]; then echo "  (нет)"; fi

# Построчный diff сигнатур для изменившихся классов
if [ "$SHOW_SIGS" = "--signatures" ] && [ -n "$changed" ]; then
    echo
    echo "=== сигнатуры изменившихся классов"
    # извлечь блок класса: от "-- CLASS fqcn" до следующего "-- CLASS" или "== MOD"
    extract() {
        awk -v target="$2" '
            /^-- CLASS / { on = ($3 == target) }
            /^== MOD /   { on = 0 }
            on
        ' "$1"
    }
    while read -r fqcn; do
        [ -z "$fqcn" ] && continue
        echo
        echo "--- $fqcn"
        extract "$A" "$fqcn" > "$TMP/sa"
        extract "$B" "$fqcn" > "$TMP/sb"
        diff -u "$TMP/sa" "$TMP/sb" | sed '1,2d' | sed 's/^/    /'
    done <<< "$changed"
fi

echo
echo "=== моды (версии)"
echo "--- A: $A"
awk '/^== MOD /{ m=$0; sub(/^== MOD /,"",m); getline v; sub(/^[ \t]*version /,"",v); printf "  %-52s %s\n", m, v }' "$A"
echo "--- B: $B"
awk '/^== MOD /{ m=$0; sub(/^== MOD /,"",m); getline v; sub(/^[ \t]*version /,"",v); printf "  %-52s %s\n", m, v }' "$B"
