# T440p Hardware Integrity

Hardware integrity / tamper checker dla Linuxa, przygotowany pod **Lenovo ThinkPad T440p**.

Program zapisuje zaufaną konfigurację sprzętową jako `baseline`, a następnie może porównywać z nią aktualny sprzęt. Przy starcie systemu kontrolę wykonuje usługa systemd.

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
- `lspci`.

Na Arch Linux wymagane narzędzia można zainstalować poleceniem:

```bash
sudo pacman -S dmidecode pciutils util-linux
```

## Instalacja

Nadaj instalatorowi prawa wykonywania:

```bash
chmod +x install.sh
```

Uruchom:

```bash
sudo ./install.sh
```

Instalator sprawdza obecność wymaganych poleceń, a następnie instaluje:

```text
/usr/local/bin/t440p-integrity
/usr/local/bin/t440p-integrity-shell-alert
/etc/systemd/system/t440p-integrity.service
```

Tworzy również:

```text
/var/lib/t440p-integrity/
```

i ustawia dla tego katalogu uprawnienia `0700`.

Usługa `t440p-integrity.service` zostaje włączona przez:

```text
systemctl enable t440p-integrity.service
```

Instalator wykonuje również `systemctl daemon-reload`.

Jeżeli instalator został uruchomiony przez `sudo` z konta zwykłego użytkownika, dodaje do jego `~/.bashrc` hook uruchamiający:

```text
/usr/local/bin/t440p-integrity-shell-alert
```

## Pierwsze uruchomienie

Po instalacji zapisz aktualną, zaufaną konfigurację:

```bash
sudo t440p-integrity enroll
```

Następnie sprawdź ją:

```bash
sudo t440p-integrity check
```

Przy zgodnej konfiguracji otrzymasz:

```text
✓ Hardware integrity OK
SHA256: ...
```

## Komendy

### `enroll`

```bash
sudo t440p-integrity enroll
```

Zapisuje aktualny sprzęt jako nowy baseline.

Działa również alias:

```bash
sudo t440p-integrity enrol
```

Przed zapisaniem checker sprawdza, czy snapshot zawiera podstawowe dane CPU, RAM-u, dysków oraz wymagane informacje DMI.

Po poprawnym zapisaniu baseline poprzednia flaga alarmowa jest usuwana.

### `check`

```bash
sudo t440p-integrity check
```

Porównuje aktualny sprzęt z zapisanym baseline.

Jeżeli konfiguracja jest zgodna:

```text
✓ Hardware integrity OK
SHA256: ...
```

Jeżeli sprzęt się różni:

```text
⚠ HARDWARE INTEGRITY FAILURE

- ram[1]: oczekiwano {...}

Baseline SHA256: ...
Current  SHA256: ...
```

Wyświetlane są konkretne różnice między baseline a aktualnym snapshotem.

### `show`

```bash
sudo t440p-integrity show
```

Pokazuje aktualny snapshot sprzętu w JSON.

### `baseline`

```bash
sudo t440p-integrity baseline
```

Pokazuje zapisany baseline w JSON.

Wszystkie komendy programu wymagają uruchomienia jako root.

## Automatyczne sprawdzanie przy starcie

Unit systemd zawiera:

```ini
After=local-fs.target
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
/var/lib/t440p-integrity/baseline.json
```

Katalog `/var/lib/t440p-integrity` ma uprawnienia `0700`, a podczas zapisu plik tymczasowy baseline otrzymuje `0600`.

Baseline jest zapisywany przez plik tymczasowy, a następnie podmieniany przez `os.replace()`.

Program nie aktualizuje baseline automatycznie. Zmiana zaufanej konfiguracji wymaga ręcznego:

```bash
sudo t440p-integrity enroll
```

Baseline zawiera dane identyfikujące konfigurację sprzętową komputera, m.in. UUID systemu oraz numery seryjne części sprzętu. Nie jest częścią repozytorium — każdy komputer tworzy własny baseline podczas `enroll`.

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

T440p Hardware Integrity jest narzędziem do wykrywania zmian konfiguracji sprzętowej. Nie jest sprzętowym root-of-trust ani zamiennikiem TPM.

Osoba posiadająca pełny dostęp `root` może zmodyfikować program, usługę systemd albo zapisany baseline, więc checker nie zapewnia ochrony przed atakującym mającym pełną kontrolę nad systemem operacyjnym.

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
