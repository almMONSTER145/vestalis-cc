#!/bin/bash
# Извлекает CC-периферии из декомпилированных txt: тип периферии + сигнатуры методов.
# MT = mainThread=true (каждый вызов синхронно уходит в поток сервера).
# Цель — компактный вид, чтобы не читать 47 МБ декомпиляции в контекст.
awk '
function flushpending(   i) {
  if (pending != "" ) { printf "TYPE %s\n", pending; pending="" }
}
/^=== C:/ {
  p=$0; sub(/^=== C:[ \t]*/,"",p);
  n=p; sub(/.*[\\/]/,"",n); sub(/ ==$/,"",n);
  hdr=n; printed=0; next
}
/public final String getType\(\)/ {
  getline nl; gsub(/^[ \t]+/,"",nl); gsub(/[;"]$/,"",nl); sub(/return /,"",nl);
  pending=nl; next
}
/@LuaFunction/ {
  if(!printed){ printf "\n## %s%s\n", hdr, (pending?" ["pending"]":""); pending=""; printed=1 }
  mt = ($0 ~ /mainThread *= *true/) ? "MT" : "  ";
  getline sig; gsub(/^[ \t]+/,"",sig); gsub(/[ \t]+$/,"",sig);
  sub(/ throws .*/,"",sig); sub(/ \{$/,"",sig);
  sub(/public final /,"",sig); sub(/public /,"",sig);
  sub(/Map<Integer, Map<String, \?>>/,"table",sig);
  sub(/Optional<[^>]*>/,"opt",sig); sub(/IComputerAccess [A-Za-z]+,? ?/,"",sig);
  printf "%s %s\n", mt, sig
}
' "$@"
