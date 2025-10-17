# UPS MQTT Publisher for Home Assistant (BVSE800)

This script retrieves data from the BVSE800 UPS (Uninterruptible Power Supply) using `upsc` and publishes it to Home Assistant via MQTT Discovery. All sensors are created automatically and include UPS status, voltage, frequency, battery charge, and more.

## Features

- Supports **MQTT Discovery** in Home Assistant
- Publishes **only existing UPS parameters**
- **Single device** in HA with user-friendly sensor names
- `UPS Status` sensor with textual state (`Online`, `On Battery`, `Low Battery`)
- Includes `Last Update` sensor
- Supports `availability_topic` (`online` / `offline`)

## Requirements

- Debian / Ubuntu with the following packages installed:
  ```bash
  sudo apt install nut-client mosquitto-clients jq
  ```
- Configured MQTT broker
- Home Assistant with MQTT Discovery support

## Setup

1. Copy the script and create a configuration directory:
   ```bash
   mkdir -p /root/ups-json-publisher
   cp mqtt_upsc_script.sh /root/ups-json-publisher/
   ```

2. Create the `config.sh` file with MQTT settings:
   ```bash
   # /root/ups-json-publisher/config.sh
   mqtt_broker="192.168.1.10"
   mqtt_port="1883"
   mqtt_username="mqtt_user"
   mqtt_password="mqtt_password"
   mqtt_client_id="ups_publisher"
   ```

3. Make the script executable:
   ```bash
   chmod +x /root/ups-json-publisher/mqtt_upsc_script.sh
   ```

## Running the Script

```bash
./mqtt_upsc_script.sh <device_name>
```

Example:
```bash
./mqtt_upsc_script.sh bvse800
```

The script will publish all UPS sensors to Home Assistant, including `UPS Status`, voltage, battery charge, and other parameters.

## Automation

It is recommended to run the script using `systemd` or `cron` to periodically update UPS data.

## License

This script is licensed under [GPLv3](LICENSE).

