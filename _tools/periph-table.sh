#!/usr/bin/env bash
# Собирает сводную таблицу периферий из выгрузок SigDump.
#
#   bash _tools/periph-table.sh > _tools/peripherals.txt
#
# Источник истины по числам методов и mainThread — только sigs-*.txt.
# Колонка «имя периферии» берётся из таблицы ниже и заполняется только
# подтверждёнными именами. Подтверждено = имя объявлено в доке как результат
# getType() либо получено вызовом peripheral.getType() в игре. Всё остальное —
# unver: такие имена в peripheral.wrap использовать нельзя.
#
# Отдельный случай — NONE. Периферии, зарегистрированные через
# ComputerCraftAPI.registerGenericSource, имени типа не имеют вовсе; у них
# есть только Java-метод id(), не видимый из Lua. Это все шесть периферий
# create_radar — подробности в CC-SENSORS.md, начало раздела «Create Radar».
set -euo pipefail
cd "$(dirname "$0")/.."

SURV10=_tools/sigs-surv10.txt
YANS6=_tools/sigs-yans6.txt
[ -f "$SURV10" ] || { echo "нет $SURV10 — сначала запустите SigDump.java" >&2; exit 1; }

# мод|класс -> имя периферии -> статус (dock|game|none)
names() {
cat <<'NAMES'
bits_n_bobs|HeadlampPeripheral	Create_Bits_N_Bobs_Headlamp	game
CreateNumismatics|BankTerminalPeripheral	Numismatics_BankTerminal	game
CreateNumismatics|BrassDepositorPeripheral	Numismatics_Depositor	game
CreateNumismatics|SalepointPeripheral	Numismatics_Salepoint	game
CreateNumismatics|VendorPeripheral	Numismatics_Vendor	game
createfactorycontroller|FactoryControllerPeripheral	factory_controller	game
vista|ViewFinderPeripheral	view_finder	game
vista|WaveGatePeripheral	wave_gate	game
createoreexcavation|OreVeinFinderTurtle$Peripheral	coe_vein_finder	game
simurail|PhysicsBogeyPeripheral	Simurail_PhysicsBogey	dock
simurail|ProbeReaderPeripheral	Simurail_ProbeReader	dock
simurail|RemoteControllerPeripheral	Simurail_RemoteController	dock
createpropulsion|CreativeThrusterPeripheral	creative_thruster	dock
createpropulsion|CreativeVectorThrusterPeripheral	creative_vector_thruster	dock
createpropulsion|IonThrusterPeripheral	ion_thruster	dock
createpropulsion|RedstoneTransmissionPeripheral	redstone_transmission	dock
createpropulsion|SolidFuelThrusterPeripheral	solid_fuel_thruster	dock
createpropulsion|StirlingEnginePeripheral	stirling_engine	dock
createpropulsion|ThrusterPeripheral	thruster	dock
createpropulsion|TiltAdapterPeripheral	tilt_adapter	dock
createpropulsion|VectorThrusterPeripheral	vector_thruster	dock
createpropulsion|LiquidVectorThrusterPeripheral	liquid_vector_thruster	unver
createpropulsion|CoralGeneratorPeripheral	coral_generator	unver
cc-tweaked|EnergyMethods	energy_storage	dock
cc-tweaked|FluidMethods	fluid_storage	dock
cc-tweaked|InventoryMethods	inventory	dock
cc-tweaked|WiredModemPeripheral	peripheral_hub	dock
neoperipheral|CannonMountPeripheral	cannon_mount	dock
neoperipheral|FixedCannonMountPeripheral	fixed_mount	dock
neoperipheral|CompactCannonMountPeripheral	compact_mount	dock
neoperipheral|CompactFlapPeripheral	compact_flap	dock
neoperipheral|JetPeripheral	synaxis_jet	dock
neoperipheral|DynamicMotorPeripheral	synaxis_dynamic_motor	dock
neoperipheral|AnchorPeripheral	synaxis_anchor	dock
neoperipheral|CameraPeripheral	synaxis_camera	dock
neoperipheral|KineticResistorPeripheral	synaxis_kinetic_resistor	dock
neoperipheral|SableEnginePeripheral	neo_sable_engine	dock
neoperipheral|RadarPeripheral	neo_radar	dock
neoperipheral|EntityRadarPeripheral	neo_entity_radar	dock
neoperipheral|TriangleRadarPeripheral	neo_triangle_radar	dock
neoperipheral|NfcMasterPeripheral	neo_nfc_master	dock
neoperipheral|SocketPeripheral	neo_socket	dock
neoperipheral|LinkedControllerHubPeripheral	linked_controller_hub	dock
neoperipheral|CryptoPeripheral	neo_crypto	dock
neoperipheral|ModemPeripheral	neo_modem	dock
neoperipheral|NfcReaderPeripheral	neo_nfc_reader	dock
create_radar|RadarBearingPeripheral	NONE	none
create_radar|PlaneRadarPeripheral	NONE	none
create_radar|PitchControllerPeripheral	NONE	none
create_radar|YawControllerPeripheral	NONE	none
create_radar|FireControllerPeripheral	NONE	none
create_radar|MonitorPeripheral	NONE	none
NAMES
}

extract() { # $1 = sigs-файл, $2 = метка инстанса
  awk -v inst="$2" '
    function modver(j,   v) {
      v = j; sub(/\.jar$/, "", v)
      sub(/-(neoforge|forge|fabric)-/, "-", v)
      if (match(v, /-[0-9]/)) { mod = substr(v, 1, RSTART-1); ver = substr(v, RSTART+1) }
      else { mod = v; ver = "-" }
      return mod "\t" ver
    }
    /^== MOD/     { modjar = $3; next }
    /^   version/ { verstr = $2; next }
    /^-- CLASS/ {
      if (cls != "") printf "%s\t%s\t%s\t%d\t%d\t%s\t%s\n", cls, cmod, cver, tot, mt, mts, inst
      split(modver(modjar), a, "\t"); cmod = a[1]; cver = verstr
      cls = $3; sub(/.*\./, "", cls); tot = 0; mt = 0; mts = ""
      next
    }
    /^MT / {
      tot++; mt++
      n = $0; sub(/\(.*/, "", n); sub(/.* /, "", n)
      mts = (mts == "" ? n : mts "," n); next
    }
    /^-- / { tot++; next }
    END { if (cls != "") printf "%s\t%s\t%s\t%d\t%d\t%s\t%s\n", cls, cmod, cver, tot, mt, mts, inst }
  ' "$1"
}

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
names > "$tmp/names.tsv"
extract "$SURV10" Surv10 > "$tmp/all.tsv"
[ -f "$YANS6" ] && extract "$YANS6" CreateYans6 >> "$tmp/all.tsv"

awk -F'\t' '
  FILENAME == ARGV[1] { st[$1] = $3; nm[$1] = $2; next }
  {
    cls = $1; mod = $2; key = mod "|" cls; inst = $7
    if (!(key in seen)) { seen[key] = 1; order[++n] = key; MOD[key] = mod; CLS[key] = cls }
    if (I[key] == "") I[key] = inst; else if (I[key] != inst) I[key] = I[key] "," inst
    # числа берём из строки первого инстанса в выгрузке (Surv10); если в
    # другом инстансе они отличаются — помечаем строку, не перезаписываем
    if (!(key in T)) { T[key] = $4; M[key] = $5; S[key] = $6; V[key] = $3 }
    else if (T[key] != $4 || M[key] != $5) D[key] = 1
  }
  END {
    nc = 0; nmt = 0; nmth = 0
    for (i = 1; i <= n; i++) {
      k = order[i]
      name = (k in nm) ? nm[k] : "—"
      if ((k in st) && st[k] == "none") name = "NONE:no type name"
      else if ((k in st) && st[k] == "unver") name = name " (unverified)"
      if (I[k] ~ /(^|,)Surv10/) { nc++; nmth += T[k]; nmt += M[k] }
      printf "%s\t%s\t%s\t%s\t%d\t%d\t%s\t%s%s\n",
             MOD[k], V[k], CLS[k], name, T[k], M[k], (S[k] == "" ? "—" : S[k]), I[k],
             (k in D ? " METHOD-COUNT-DIFF" : "")
    }
    printf "TOTAL_CLASSES\tSurv10=%d\n", nc
    printf "TOTAL_METHODS\tSurv10=%d\n", nmth
    printf "TOTAL_MT\tSurv10=%d\n", nmt
  }
' "$tmp/names.tsv" "$tmp/all.tsv" | sort -f
