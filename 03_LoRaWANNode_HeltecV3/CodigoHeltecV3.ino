/****************************************************
  Nodo LoRaWAN (OTAA, Clase A) + BMP280
****************************************************/

#include "LoRaWan_APP.h"
#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BMP280.h>

// ======================== Debug por Serial ========================
// Ponlo en 0 para el despliegue final (ahorra algo de energía)
#define DEBUG_SERIAL 1
#if DEBUG_SERIAL
  #define DBG(...) Serial.printf(__VA_ARGS__)
#else
  #define DBG(...)
#endif

// ======================== Licencia y credenciales ========================
uint32_t license[4] = { 0xCB11D582,0x795B9C45,0x503A4793,0xD0D61224 };

uint8_t devEui[] = { 0x70, 0xB3, 0xD5, 0x7E, 0xD0, 0x07, 0x9A, 0xF1 };
uint8_t appEui[] = { 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00 };
uint8_t appKey[] = { 0x75, 0x87, 0x5D, 0x81, 0xB7, 0x0B, 0xAB, 0x14,
                     0x1A, 0x9D, 0x02, 0x49, 0x42, 0xB8, 0x17, 0x18 };

// Solo se usan en ABP; con OTAA se ignoran, pero la librería los exige
uint8_t nwkSKey[] = { 0x15, 0xb1, 0xd0, 0xef, 0xa4, 0x63, 0xdf, 0xbe,
                      0x3d, 0x11, 0x18, 0x1e, 0x1e, 0xc7, 0xda, 0x85 };
uint8_t appSKey[] = { 0xd7, 0x2c, 0x78, 0x75, 0x8c, 0xdc, 0xca, 0xbf,
                      0x55, 0xee, 0x4a, 0x77, 0x8d, 0x16, 0xef, 0x67 };
uint32_t devAddr = (uint32_t)0x007e6ae1;

// ======================== Configuración LoRaWAN ========================
uint16_t userChannelsMask[6] = { 0x00FF, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000 };

LoRaMacRegion_t loraWanRegion = LORAMAC_REGION_US915;
DeviceClass_t   loraWanClass  = CLASS_A;          // <-- Clase A (antes era C)

uint32_t appTxDutyCycle   = 5UL * 60UL * 1000UL;  // 5 minutos (300 000 ms)
bool overTheAirActivation = true;
bool loraWanAdr           = true;
bool isTxConfirmed        = false;                // uplink SIN confirmar: ahorra batería
uint8_t appPort           = 2;
uint8_t confirmedNbTrials = 4;                    // solo aplica si isTxConfirmed = true

// ======================== BMP280 (bus I2C1 dedicado) ========================
#define BMP_SDA 6   // J3 pin 17
#define BMP_SCL 5   // J3 pin 16

TwoWire I2CBMP(1);
Adafruit_BMP280 bmp(&I2CBMP);
bool bmpReady = false;

const float SEA_LEVEL_HPA = 1013.25;  // presión de referencia para la altitud

// ======================== Vext (alimenta la OLED) ========================
void VextOFF() {
  pinMode(Vext, OUTPUT);
  digitalWrite(Vext, HIGH);   // HIGH = OFF -> OLED sin alimentación
}

// ======================== Inicialización del BMP280 ========================
static bool initBMP() {
  if (bmp.begin(0x76) || bmp.begin(0x77)) {
    // MODO FORZADO: el sensor mide solo cuando se lo pedimos y
    // vuelve a dormir -> consumo mínimo entre transmisiones
    bmp.setSampling(Adafruit_BMP280::MODE_FORCED,
                    Adafruit_BMP280::SAMPLING_X2,    // temperatura
                    Adafruit_BMP280::SAMPLING_X16,   // presión
                    Adafruit_BMP280::FILTER_OFF,     // sin filtro IIR (1 muestra por ciclo)
                    Adafruit_BMP280::STANDBY_MS_500);
    bmpReady = true;
    DBG("BMP280 OK\n");
  } else {
    bmpReady = false;
    DBG("BMP280 NO detectado\n");
  }
  return bmpReady;
}

// ======================== Armado de la trama ========================
// Payload (6 bytes, big-endian):
//   [0..1] temperatura  int16   (°C x 100)
//   [2..3] presión      uint16  (hPa x 10)
//   [4..5] altitud      int16   (m x 10)
static bool prepareTxFrame(uint8_t port) {
  // Si el sensor falló en el arranque, reintenta en cada ciclo
  if (!bmpReady && !initBMP()) return false;

  // Dispara una medición única y espera a que termine
  if (!bmp.takeForcedMeasurement()) {
    DBG("Fallo en medicion forzada\n");
    return false;
  }

  float tempC    = bmp.readTemperature();
  float presPa   = bmp.readPressure();
  float pres_hPa = presPa / 100.0f;
  float alt_m    = bmp.readAltitude(SEA_LEVEL_HPA);

  if (isnan(tempC) || presPa <= 0) {
    DBG("Lectura no valida\n");
    return false;
  }

  int16_t  tempI = (int16_t)roundf(tempC * 100.0f);
  uint16_t presI = (uint16_t)roundf(pres_hPa * 10.0f);
  int16_t  altI  = (int16_t)constrain(roundf(alt_m * 10.0f), -32768.0f, 32767.0f);

  appData[0] = (tempI >> 8) & 0xFF;  appData[1] = tempI & 0xFF;
  appData[2] = (presI >> 8) & 0xFF;  appData[3] = presI & 0xFF;
  appData[4] = (altI  >> 8) & 0xFF;  appData[5] = altI  & 0xFF;
  appDataSize = 6;

  DBG("T=%.2f C | P=%.2f hPa | Alt=%.1f m | Hex: ", tempC, pres_hPa, alt_m);
  for (int i = 0; i < appDataSize; i++) DBG("%02X ", appData[i]);
  DBG("\n");
  return true;
}

// ======================== Setup ========================
void setup() {
#if DEBUG_SERIAL
  Serial.begin(115200);
#endif
  Mcu.setlicense(license, HELTEC_BOARD);
  Mcu.begin(HELTEC_BOARD, SLOW_CLK_TPYE);

  VextOFF();                       // OLED apagada desde el arranque

  I2CBMP.begin(BMP_SDA, BMP_SCL);
  I2CBMP.setClock(400000);
  initBMP();

  deviceState = DEVICE_STATE_INIT;
}

// ======================== Loop (máquina de estados LoRaWAN) ========================
void loop() {
  switch (deviceState) {
    case DEVICE_STATE_INIT:
#if (LORAWAN_DEVEUI_AUTO)
      LoRaWAN.generateDeveuiByChipID();
#endif
      LoRaWAN.init(loraWanClass, loraWanRegion);
      LoRaWAN.setDefaultDR(3);
      break;

    case DEVICE_STATE_JOIN:
      LoRaWAN.join();
      break;

    case DEVICE_STATE_SEND:
      if (prepareTxFrame(appPort)) {
        LoRaWAN.send();
      }
      // Si la lectura falló no se transmite, pero igual se agenda el siguiente ciclo
      deviceState = DEVICE_STATE_CYCLE;
      break;

    case DEVICE_STATE_CYCLE:
      txDutyCycleTime = appTxDutyCycle + randr(-APP_TX_DUTYCYCLE_RND, APP_TX_DUTYCYCLE_RND);
      LoRaWAN.cycle(txDutyCycleTime);
      deviceState = DEVICE_STATE_SLEEP;
      break;

    case DEVICE_STATE_SLEEP:
      LoRaWAN.sleep(loraWanClass);
      break;

    default:
      deviceState = DEVICE_STATE_INIT;
      break;
  }
}