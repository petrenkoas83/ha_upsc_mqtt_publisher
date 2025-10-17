#!/bin/bash
################################################################################
# UPS MQTT Publisher for Home Assistant (BVSE800)
# Features:
# - MQTT Discovery
# - UPS status with icons
# - Availability tracking
# - Last update timestamp sensor
# - Only existing UPS parameters published
# - Friendly names for sensors
################################################################################

UPS_JSON_PUBLISHER_DIR="/root/ups-json-publisher"

if [ $# -ne 1 ]; then
    echo "Usage: $0 <device_name>"
    exit 1
fi

device_name=$1
device_name_lc=$(echo "$device_name" | tr '[:upper:]' '[:lower:]')  # lowercase for HA
availability_topic="homeassistant/sensor/${device_name_lc}/availability"

# Load MQTT configuration
source "$UPS_JSON_PUBLISHER_DIR/config.sh"

# === Check UPS availability ===
upsc_output=$(upsc "$device_name" 2>/dev/null)
if [ -z "$upsc_output" ]; then
    echo "⚠️ UPS '$device_name' is not reachable."
    mosquitto_pub -h "$mqtt_broker" -p "$mqtt_port" -u "$mqtt_username" -P "$mqtt_password" \
        -i "$mqtt_client_id" -t "$availability_topic" -m "offline" -r
    exit 1
fi

# UPS is online
mosquitto_pub -h "$mqtt_broker" -p "$mqtt_port" -u "$mqtt_username" -P "$mqtt_password" \
    -i "$mqtt_client_id" -t "$availability_topic" -m "online" -r

# === Convert UPS output to associative array ===
declare -A ups_data
while IFS=: read -r key value; do
    key=$(echo "$key" | sed 's/^[ \t]*//;s/[ \t]*$//')
    value=$(echo "$value" | sed 's/^[ \t]*//;s/[ \t]*$//')
    ups_data["$key"]="$value"
done <<< "$upsc_output"

# === MQTT publish helper ===
publish_mqtt() {
    local topic=$1
    local payload=$2
    mosquitto_pub -h "$mqtt_broker" -p "$mqtt_port" -u "$mqtt_username" -P "$mqtt_password" \
        -i "$mqtt_client_id" -t "$topic" -m "$payload" -r
}

base_topic="homeassistant/sensor/${device_name_lc}"
state_base_topic="homeassistant/sensor/${device_name_lc}"
dev_name="$device_name_lc"

# === Friendly names for sensors ===
get_friendly_name() {
    case $1 in
        "ups.status") echo "UPS Status" ;;
        "input.voltage") echo "Input Voltage" ;;
        "output.voltage") echo "Output Voltage" ;;
        "input.frequency") echo "Input Frequency" ;;
        "battery.charge") echo "Battery Charge" ;;
        "battery.voltage") echo "Battery Voltage" ;;
        "ups.load") echo "UPS Load" ;;
        "ups.last_update") echo "Last Update" ;;
        "ups.input.current.nominal") echo "Input Current Nominal" ;;
        "ups.delay.shutdown") echo "Shutdown Delay" ;;
        "ups.delay.start") echo "Startup Delay" ;;
        "ups.beeper.status") echo "Beeper Status" ;;
        "ups.type") echo "UPS Type" ;;
        *) echo "$1" ;;
    esac
}

# === Sensor metadata ===
declare -A sensors=(
    ["ups.status"]="status"
    ["input.voltage"]="voltage"
    ["output.voltage"]="voltage"
    ["input.frequency"]="frequency"
    ["battery.charge"]="battery"
    ["battery.voltage"]="voltage"
    ["ups.load"]="power"
    ["ups.last_update"]="timestamp"
    ["ups.input.current.nominal"]="current"
    ["ups.delay.shutdown"]="duration"
    ["ups.delay.start"]="duration"
    ["ups.beeper.status"]="status"
    ["ups.type"]="status"
)

declare -A icons=(
    ["ups.status"]="mdi:power-plug"
    ["input.voltage"]="mdi:flash"
    ["output.voltage"]="mdi:flash"
    ["input.frequency"]="mdi:sine-wave"
    ["battery.charge"]="mdi:battery"
    ["battery.voltage"]="mdi:battery"
    ["ups.load"]="mdi:power-plug"
    ["ups.last_update"]="mdi:clock-outline"
    ["ups.input.current.nominal"]="mdi:current-ac"
    ["ups.delay.shutdown"]="mdi:timer-sand"
    ["ups.delay.start"]="mdi:timer-sand"
    ["ups.beeper.status"]="mdi:volume-high"
    ["ups.type"]="mdi:power"
)

declare -A units=(
    ["ups.status"]=""
    ["input.voltage"]="V"
    ["output.voltage"]="V"
    ["input.frequency"]="Hz"
    ["battery.charge"]="%"
    ["battery.voltage"]="V"
    ["ups.load"]="%"
    ["ups.last_update"]=""
    ["ups.input.current.nominal"]="A"
    ["ups.delay.shutdown"]="s"
    ["ups.delay.start"]="s"
    ["ups.beeper.status"]=""
    ["ups.type"]=""
)

# === Publish discovery configs only for existing data ===
for key in "${!sensors[@]}"; do
    # Skip sensors that are missing (except ups.last_update)
    if [[ "$key" != "ups.last_update" ]] && [[ -z "${ups_data[$key]}" ]]; then
        continue
    fi

    uniq_id="${device_name_lc}_${key//./_}"
    state_topic="${state_base_topic}/${uniq_id}/state"
    config_topic="${base_topic}/${uniq_id}/config"
    icon="${icons[$key]}"
    unit="${units[$key]}"
    device_class="${sensors[$key]}"
    friendly_name="$(get_friendly_name "$key")"

    config_payload=$(jq -n \
        --arg name "$friendly_name" \
        --arg uniq_id "$uniq_id" \
        --arg device_class "$device_class" \
        --arg unit_of_measurement "$unit" \
        --arg state_topic "$state_topic" \
        --arg avail_topic "$availability_topic" \
        --arg icon "$icon" \
        --arg dev_name "$dev_name" \
        '{name: $name, uniq_id: $uniq_id, device_class: $device_class, unit_of_measurement: $unit_of_measurement,
          state_topic: $state_topic, availability_topic: $avail_topic, payload_available: "online",
          payload_not_available: "offline", icon: $icon, device: {name: $dev_name, identifiers: [$dev_name]}}')

    publish_mqtt "$config_topic" "$config_payload"
done

# === Publish current sensor states ===
for key in "${!sensors[@]}"; do
    uniq_id="${device_name_lc}_${key//./_}"
    state_topic="${state_base_topic}/${uniq_id}/state"

    # Skip non-existing keys (except last_update)
    if [[ "$key" != "ups.last_update" ]] && [[ -z "${ups_data[$key]}" ]]; then
        continue
    fi

    if [ "$key" = "ups.status" ]; then
        value="${ups_data[$key]}"
        case "$value" in
            OL) value="Online (Mains Power)" ;;
            OB) value="On Battery" ;;
            LB) value="Low Battery" ;;
            CHRG) value="Charging" ;;
            DISCHRG) value="Discharging" ;;
            BYPASS) value="Bypass" ;;
            CAL) value="Calibration" ;;
            OFF) value="Off" ;;
            TRIM) value="AVR Trim" ;;
            BOOST) value="AVR Boost" ;;
            *) value="Unknown ($value)" ;;
        esac
        publish_mqtt "$state_topic" "$value"
        continue
    fi

    if [ "$key" = "ups.last_update" ]; then
        timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
        publish_mqtt "$state_topic" "$timestamp"
        continue
    fi

    value="${ups_data[$key]}"
    publish_mqtt "$state_topic" "$value"
done

echo "✅ UPS '$device_name' published as single device with friendly sensor names."

