# T440p Hardware Integrity — Nightly TPM 1.2

> **Nightly:** ta gałąź używa TPM 1.2 do ochrony klucza szyfrującego baseline. Format baseline jest niekompatybilny ze stabilnym `baseline.json`.


Hardware integrity / tamper checker dla Linuxa, przygotowany pod **Lenovo ThinkPad T440p**.

Program zapisuje zaufaną konfigurację sprzętową jako zaszyfrowany `baseline`, a następnie może porównywać z nią aktualny sprzęt. Baseline jest szyfrowany przez AES-256-GCM, a losowy klucz AES jest sealowany przez TPM 1.2 pod SRK. Przy starcie systemu kontrolę wykonuje usługa systemd i nie wymaga wpisywania hasła.

Jeżeli wykryta zostanie zmiana sprzętu, checker:

- pokazuje dokładne różnice,
- zapisuje flagę `/run/t440p-integrity-failed`,
- kończy sprawdzanie kodem błędu,
- zapisuje wynik usługi w journalu,
- powoduje wyświetlenie alertu przy uruchomieniu nowej sesji Bash, jeśli instalator dodał shell hook.

## Co jest sprawdzane

### CPU

Zapisywane są dane zwracane przez `lscpu`:

- architektura,
- Vendor ID,
- model CPU,
- liczba logicznych CPU,
- liczba rdzeni na socket,
- liczba wątków na rdzeń,
- liczba socketów.

Checker wymusza `LC_ALL=C`, dzięki czemu parsowanie danych nie zależy od języka systemu.

### RAM

Dane o modułach RAM są pobierane przez `dmidecode`.

Zapisywane są:

- pojemność,
- locator,
- bank locator,
- typ,
- prędkość,
- producent,
- numer seryjny,
- part number,
- configured memory speed.

Lista modułów jest sortowana przed utworzeniem fingerprintu.

Dzięki temu checker może wykryć m.in. wyjęcie, dodanie lub zmianę modułu RAM.

### Dyski

Dla wykrytych wewnętrznych dysków zapisywane są:

- model,
- numer seryjny,
- rozmiar w bajtach.

Checker pomija:

- `zram`,
- urządzenia inne niż `TYPE=disk`,
- dyski z transportem USB,
- urządzenia oznaczone jako removable,
- urządzenia oznaczone jako hotplug.

Lista jest sortowana po numerze seryjnym, modelu i rozmiarze, więc zmiana kolejności `/dev/sda`, `/dev/sdb` itd. nie powinna sama powodować alarmu.

### System / płyta główna / BIOS / EC

Z DMI/sysfs pobierane są:

- product name,
- product version,
- product UUID,
- product serial,
- board vendor,
- board name,
- board version,
- board serial,
- BIOS vendor,
- BIOS version,
- BIOS date.

Na ThinkPadzie checker próbuje dodatkowo odczytać z `dmesg` wersję BIOS-u i EC raportowaną przez `thinkpad_acpi`.

Brak dostępu do tej informacji nie powoduje przerwania całego zbierania danych — pole `thinkpad_bios_ec` otrzyma wtedy wartość `null`.

### PCI

Monitorowane są urządzenia PCI należące do klas:

- `0200` — Ethernet,
- `0280` — kontrolery sieciowe / Wi-Fi,
- `0300` — VGA,
- `0302` — kontrolery 3D,
- `0403` — audio.

Fingerprint zawiera:

- slot,
- class ID,
- vendor ID,
- device ID,
- revision.

Checker korzysta z numerycznych danych `lspci -D -n`. Nie zapisuje nazw z `pci.ids`, aktualnego sterownika ani listy modułów kernela.

## Wymagania

Potrzebne są:

- Linux,
- Python 3,
- systemd,
- `dmidecode`,
- `lscpu`,
- `lsblk`,
- `lspci`,
- TPM **1.2** widoczny jako `/dev/tpm0`,
- TrouSerS / `tcsd`,
- `tpm-tools` (`tpm_takeownership`, `tpm_sealdata`, `tpm_unsealdata`),
- Python `cryptography` (AES-GCM).

Na Arch Linux większość zależności:

```bash
sudo pacman -S dmidecode pciutils util-linux python-cryptography trousers
```

`tpm-tools` dla TPM 1.2 może wymagać AUR / Chaotic-AUR.

Sprawdzenie TPM:

```bash
cat /sys/class/tpm/tpm0/tpm_version_major
cat /sys/class/tpm/tpm0/owned
```

Ta wersja nightly oczekuje `tpm_version_major = 1`.

## Instalacja

Nadaj instalatorowi prawa wykonywania:

```bash
chmod +x install.sh
```

Uruchom:

```bash
sudo ./install.sh
```

Instalator:

- sprawdza narzędzia sprzętowe i TPM 1.2,
- sprawdza moduł Python `cryptography`,
- instaluje program, shell-alert i unit systemd,
- tworzy `/var/lib/t440p-integrity/` z prawami `0700`,
- uruchamia i włącza `tcsd.service`,
- włącza `t440p-integrity.service`.

### Pierwsze uruchomienie po wyczyszczeniu TPM

Jeżeli `owned` wynosi `0`:

```bash
sudo t440p-integrity tpm-init
```

`tpm-init` wykonuje `TakeOwnership` dla TPM 1.2 i ustawia SRK oraz owner auth na TSS well-known secret. Dzięki temu automatyczny check przy boot może wykonać `unseal` bez pytania o hasło. Następnie wykonywany jest test seal/unseal na losowym 32-bajtowym kluczu.

Po udanym teście:

```bash
sudo t440p-integrity enroll
sudo t440p-integrity check
```

`enroll` zapisze:

```text
/var/lib/t440p-integrity/baseline.enc
```

i usunie stary jawny `baseline.json`, jeżeli taki istnieje.

## Komendy

### `tpm-init`

```bash
sudo t440p-integrity tpm-init
```

Przejmuje czysty TPM 1.2 (`owned=0`) i testuje seal/unseal. Nie wykonuje TPM clear.

### `tpm-status`

```bash
sudo t440p-integrity tpm-status
```

Pokazuje wersję TPM, `owned`, `enabled`, `active`, stan `tcsd` oraz obecność zaszyfrowanego/legacy baseline.

### `enroll`

```bash
sudo t440p-integrity enroll
```

Zbiera i waliduje aktualny sprzęt. Następnie:

1. generuje losowy klucz AES-256,
2. szyfruje snapshot przez AES-256-GCM,
3. sealuje klucz AES do SRK TPM 1.2 przez `tpm_sealdata -z`,
4. zapisuje ciphertext i sealed key w jednym atomowo podmienianym `baseline.enc`,
5. usuwa legacy `baseline.json` po udanym zapisie.

Działa również alias:

```bash
sudo t440p-integrity enrol
```

### `check`

```bash
sudo t440p-integrity check
```

Program:

1. odczytuje `baseline.enc`,
2. unsealuje klucz przez TPM 1.2,
3. odszyfrowuje i uwierzytelnia AES-GCM,
4. zbiera aktualny hardware,
5. wykonuje to samo porównanie hardware co wersja stabilna.

Przy zgodnej konfiguracji:

```text
✓ Hardware integrity OK
SHA256: ...
```

Przy zmianie hardware nadal otrzymasz konkretne różnice:

```text
⚠ HARDWARE INTEGRITY FAILURE

- ram[1]: oczekiwano {...}

Baseline SHA256: ...
Current  SHA256: ...
```

Jeżeli nie uda się użyć TPM, odszyfrować baseline albo zebrać sprzętu, jest to osobny:

```text
⚠ HARDWARE INTEGRITY CHECK ERROR
```

### `show`

```bash
sudo t440p-integrity show
```

Pokazuje aktualny snapshot sprzętu w JSON.

### `baseline`

```bash
sudo t440p-integrity baseline
```

Unsealuje klucz przez TPM, odszyfrowuje `baseline.enc` i pokazuje zapisany snapshot w JSON.

Wszystkie komendy wymagają uruchomienia jako root.

## Automatyczne sprawdzanie przy starcie

Unit systemd czeka również na TrouSerS:

```ini
Wants=tcsd.service
After=local-fs.target tcsd.service
Before=display-manager.service
```

oraz uruchamia:

```text
/usr/local/bin/t440p-integrity check
```

Usługa jest typu `oneshot`, zapisuje stdout/stderr do journala i jest przypięta do `multi-user.target`.

Status:

```bash
systemctl status t440p-integrity.service
```

Logi z aktualnego uruchomienia systemu:

```bash
journalctl -u t440p-integrity -b
```

## Alert w terminalu

Jeżeli `check` wykryje zmianę sprzętu albo błąd uniemożliwiający poprawne sprawdzenie, tworzony jest:

```text
/run/t440p-integrity-failed
```

Shell hook sprawdza obecność tego pliku. Jeśli istnieje, przy uruchomieniu nowej sesji Bash pokazuje:

```text
╔══════════════════════════════════════════════════════╗
║        ⚠  HARDWARE INTEGRITY FAILURE DETECTED      ║
╚══════════════════════════════════════════════════════╝
Sprzęt różni się od zapisanego baseline.
Sprawdź szczegóły:
  sudo t440p-integrity check
  journalctl -u t440p-integrity -b
```

Flaga jest usuwana po:

- poprawnym `sudo t440p-integrity check`,
- świadomym zapisaniu nowego baseline przez `sudo t440p-integrity enroll`.

## Baseline

Baseline jest przechowywany lokalnie w:

```text
/var/lib/t440p-integrity/baseline.enc
```

Plik jest otoczką JSON zawierającą wyłącznie metadane formatu, nonce AES-GCM, ciphertext i sealed key blob TPM. Sam snapshot sprzętu nie jest zapisany jawnie.

Schemat:

```text
losowy klucz 32 B
      │
      ├── AES-256-GCM ──> zaszyfrowany snapshot
      │
      └── TPM 1.2 SRK ──> sealed key blob

sealed key + nonce + ciphertext
              │
              └──> baseline.enc
```

Klucz AES istnieje jawnie tylko w pamięci procesu oraz przez krótki czas w pliku tymczasowym pod `/run/t440p-integrity/` (tmpfs), ponieważ `tpm-tools` pracuje na plikach. Pliki tymczasowe są usuwane po operacji.

`baseline.enc` otrzymuje prawa `0600`, katalog stanu `0700`, a zapis jest wykonywany przez plik tymczasowy i `os.replace()`.

AES-GCM zapewnia jednocześnie poufność i uwierzytelnienie. Modyfikacja ciphertextu, nonce lub użycie niepasującego klucza TPM powoduje `HARDWARE INTEGRITY CHECK ERROR`, a nie zaakceptowanie zmodyfikowanego baseline.

Program nie aktualizuje baseline automatycznie. Zmiana zaufanej konfiguracji wymaga ręcznego:

```bash
sudo t440p-integrity enroll
```

### Legacy `baseline.json`

Jeżeli nightly wykryje jawny `baseline.json`, ale nie ma `baseline.enc`, `check` odmówi pracy i poprosi o ponowne `enroll`.

Po poprawnym utworzeniu `baseline.enc` legacy `baseline.json` jest usuwany zwykłym `unlink()`. Nie jest to gwarantowany secure erase, szczególnie na SSD.

## Walidacja snapshotu

`enroll` odmówi zapisania baseline, jeżeli snapshot nie zawiera wymaganych danych.

Sprawdzane są m.in.:

- obecność danych CPU,
- obecność co najmniej jednego modułu RAM,
- obecność co najmniej jednego wewnętrznego dysku,
- `product_name`,
- `product_uuid`,
- pola `Size` i `Locator` każdego wykrytego modułu RAM.

Ta sama walidacja jest wykonywana podczas `check`. Jeżeli aktualnego sprzętu nie uda się poprawnie zebrać, checker zgłasza:

```text
⚠ HARDWARE INTEGRITY CHECK ERROR
```

zamiast traktować niekompletny snapshot jak zwykłą zmianę sprzętu.

## Kody wyjścia

```text
0  operacja zakończona poprawnie / integralność OK
1  wykryto różnicę względem baseline
2  błąd programu, brak wymaganych danych, brak baseline lub niepoprawne użycie wymagające roota
```

## Ograniczenia bezpieczeństwa

Nightly zwiększa ochronę baseline w spoczynku: jawny fingerprint sprzętu nie leży już na dysku, a klucz AES jest związany z TPM 1.2.

Ta wersja **nie wiąże jeszcze sealed key z PCR-ami**. Oznacza to, że TPM może unsealować klucz także po uruchomieniu innego systemu na tym samym komputerze, o ile dostęp do SRK jest możliwy. PCR binding jest planowany jako kolejny etap nightly po sprawdzeniu stabilności PCR pomiędzy restartami i aktualizacjami.

TPM 1.2 nie zastępuje ochrony całego systemu. Osoba z pełnym dostępem `root` nadal może zmodyfikować program, unit systemd albo wyłączyć kontrolę. Projekt nie jest sprzętowym root-of-trust dla całego systemu operacyjnego.

`TPM clear` usuwa SRK i sprawia, że istniejący `baseline.enc` staje się nieodszyfrowywalny. Po świadomym clear trzeba wykonać ponownie:

```bash
sudo t440p-integrity tpm-init
sudo t440p-integrity enroll
```

## Struktura repozytorium

```text
t440p-integrity/
├── t440p-integrity
├── t440p-integrity-shell-alert
├── t440p-integrity.service
├── install.sh
├── README.md
└── LICENSE
```

## Szybki test

Sprawdzenie składni:

```bash
python3 -m py_compile t440p-integrity
bash -n install.sh
bash -n t440p-integrity-shell-alert
systemd-analyze verify t440p-integrity.service
```

Test programu:

```bash
sudo t440p-integrity tpm-status
sudo t440p-integrity tpm-init
sudo t440p-integrity enroll
sudo t440p-integrity check
```

Przy niezmienionej konfiguracji wynik powinien zawierać:

```text
✓ Hardware integrity OK
```

## Licencja

Projekt jest udostępniany na licencji **SpecialMartinek Attribution License**.

Pełny tekst licencji znajduje się w pliku [`LICENSE`](LICENSE).
