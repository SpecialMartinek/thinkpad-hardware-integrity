# T440p Hardware Integrity

Prosty hardware integrity / tamper checker dla Linuxa, napisany pierwotnie pod **Lenovo ThinkPad T440p**.

Program zapisuje zaufany stan sprzętu jako `baseline`, a następnie porównuje z nim konfigurację przy kolejnych uruchomieniach systemu.

Jeżeli wykryje zmianę sprzętu:

- `check` zwraca błąd,
- wypisuje dokładnie, co się zmieniło,
- tworzy flagę `/run/t440p-integrity-failed`,
- usługa systemd raportuje problem podczas bootowania,
- opcjonalny hook Bash wyświetla duży alert przy otwieraniu terminala.

Projekt powstał głównie do wykrywania fizycznych zmian sprzętu — np. wyjęcia lub podmiany RAM-u, dysku, Wi-Fi czy innych monitorowanych urządzeń.

---

## Co monitoruje

### CPU

Zapisywane są:

- architektura,
- Vendor ID,
- model CPU,
- liczba logicznych CPU,
- liczba rdzeni na socket,
- liczba wątków na rdzeń,
- liczba socketów.

Przykład:

```json
{
  "Architecture": "x86_64",
  "CPU(s)": "8",
  "Vendor ID": "GenuineIntel",
  "Model name": "Intel(R) Core(TM) i7-4800MQ CPU @ 2.70GHz",
  "Thread(s) per core": "2",
  "Core(s) per socket": "4",
  "Socket(s)": "1"
}
```

Output narzędzi jest wymuszany przez `LC_ALL=C`, więc checker nie zależy od języka systemu.

---

### RAM

Dla każdego zainstalowanego modułu zapisywane są m.in.:

- pojemność,
- slot / locator,
- bank,
- typ pamięci,
- prędkość,
- producent,
- numer seryjny,
- part number,
- skonfigurowana prędkość pamięci.

Dane pochodzą z SMBIOS przez `dmidecode`.

Checker wykrywa m.in.:

- wyjęcie modułu,
- dodanie modułu,
- zamianę modułu,
- zmianę pojemności,
- zmianę danych identyfikacyjnych DIMM-a.

---

### Dyski

Dla dysków wewnętrznych zapisywane są:

- model,
- numer seryjny,
- rozmiar.

Celowo ignorowane są:

- `zram`,
- dyski USB,
- pendrive'y,
- urządzenia oznaczone jako removable,
- urządzenia oznaczone jako hotplug.

Dzięki temu podpięcie pendrive'a nie wywołuje:

```text
⚠ HARDWARE INTEGRITY FAILURE
```

---

### System / płyta / BIOS

Checker zbiera z DMI:

- product name,
- product version,
- product UUID,
- product serial,
- producenta płyty,
- model płyty,
- wersję płyty,
- serial płyty,
- producenta BIOS-u,
- wersję BIOS-u,
- datę BIOS-u.

Na ThinkPadach dodatkowo próbuje zapisać wersję BIOS/EC raportowaną przez `thinkpad_acpi`.

---

### PCI

Monitorowane są wybrane klasy urządzeń:

- GPU,
- Ethernet,
- Wi-Fi / kontrolery sieciowe,
- audio.

Fingerprint PCI używa numerycznych hardware ID:

```json
{
  "slot": "0000:03:00.0",
  "class": "0280",
  "vendor": "8086",
  "device": "088f",
  "revision": "24"
}
```

Checker **nie zapisuje**:

- `Kernel driver in use`,
- `Kernel modules`,
- opisowych nazw z `pci.ids`.

Dzięki temu aktualizacja kernela lub sterownika nie powinna sama powodować zmiany fingerprintu sprzętu.

---

# Wymagania

Wymagane są:

- Linux,
- Python 3,
- systemd,
- `dmidecode`,
- `util-linux`,
- `pciutils`.

Bash jest potrzebny do opcjonalnego alertu przy otwieraniu terminala.

## Arch Linux

```bash
sudo pacman -S dmidecode pciutils util-linux
```

---

# Instalacja

Nadaj instalatorowi prawa wykonywania:

```bash
chmod +x install.sh
```

Następnie:

```bash
sudo ./install.sh
```

Instalator kopiuje pliki do:

```text
/usr/local/bin/t440p-integrity
/usr/local/bin/t440p-integrity-shell-alert
/etc/systemd/system/t440p-integrity.service
```

oraz włącza:

```text
t440p-integrity.service
```

Jeżeli instalator został uruchomiony przez `sudo` z konta zwykłego użytkownika, dodaje również hook alertu do jego:

```text
~/.bashrc
```

---

# Pierwsze uruchomienie

Po instalacji zapisz aktualny, zaufany sprzęt:

```bash
sudo t440p-integrity enroll
```

Następnie sprawdź integralność:

```bash
sudo t440p-integrity check
```

Prawidłowy wynik:

```text
✓ Hardware integrity OK
SHA256: ...
```

---

# Komendy

## Zapis baseline

```bash
sudo t440p-integrity enroll
```

Dostępny jest również alias:

```bash
sudo t440p-integrity enrol
```

Tak, wersja z jednym `l` też działa.

`enroll`:

1. zbiera aktualny fingerprint,
2. sprawdza, czy snapshot jest kompletny,
3. zapisuje baseline atomowo,
4. ustawia bezpieczne uprawnienia,
5. usuwa starą flagę alarmową.

---

## Sprawdzenie sprzętu

```bash
sudo t440p-integrity check
```

Jeżeli coś się zmieniło:

```text
⚠ HARDWARE INTEGRITY FAILURE

- ram[1]: oczekiwano {...}
```

Program pokazuje konkretne różnice pomiędzy baseline a aktualnym sprzętem.

---

## Aktualny fingerprint

```bash
sudo t440p-integrity show
```

---

## Zapisany baseline

```bash
sudo t440p-integrity baseline
```

---

# Automatyczna kontrola przy bootowaniu

Instalator aktywuje usługę:

```text
t440p-integrity.service
```

Status:

```bash
systemctl status t440p-integrity
```

Logi z aktualnego bootu:

```bash
journalctl -u t440p-integrity -b
```

Usługa jest ustawiona tak, aby checker uruchamiał się przed display managerem.

---

# Alert w terminalu

Po wykryciu zmiany sprzętu tworzony jest plik:

```text
/run/t440p-integrity-failed
```

Jeżeli aktywny jest shell hook, nowy terminal Bash pokaże:

```text
╔══════════════════════════════════════════════════════╗
║        ⚠  HARDWARE INTEGRITY FAILURE DETECTED      ║
╚══════════════════════════════════════════════════════╝
Sprzęt różni się od zapisanego baseline.
Sprawdź szczegóły:
  sudo t440p-integrity check
  journalctl -u t440p-integrity -b
```

Po poprawnym:

```bash
sudo t440p-integrity check
```

flaga znika automatycznie.

Świadome wykonanie:

```bash
sudo t440p-integrity enroll
```

również usuwa poprzedni alert.

---

# Baseline

Baseline znajduje się w:

```text
/var/lib/t440p-integrity/baseline.json
```

Uprawnienia:

```text
/var/lib/t440p-integrity/       0700
baseline.json                   0600
```

Baseline **nigdy nie aktualizuje się automatycznie**.

Zmiana zaufanej konfiguracji wymaga ręcznego:

```bash
sudo t440p-integrity enroll
```

---

# ⚠ Nie wrzucaj baseline do repo

`baseline.json` może zawierać:

- UUID komputera,
- serial komputera,
- serial płyty głównej,
- seriale dysków,
- informacje identyfikacyjne RAM-u.

Dlatego:

```text
/var/lib/t440p-integrity/baseline.json
```

**nie powinien być publikowany w repozytorium.**

Każdy komputer ma wygenerować własny baseline:

```bash
sudo t440p-integrity enroll
```

---

# Kody wyjścia

```text
0  integralność OK
1  wykryto zmianę sprzętu
2  błąd checkera / niekompletny snapshot
```

Dzięki temu program nadaje się również do użycia w innych skryptach i usługach systemowych.

---

# Co checker celowo ignoruje

Program nie fingerprintuje danych, które normalnie zmieniają się podczas pracy systemu.

Nie monitoruje np.:

- poziomu naładowania baterii,
- aktualnej pojemności baterii,
- `zram`,
- dysków USB,
- pendrive'ów,
- aktualnie załadowanych sterowników,
- dynamicznych taktowań CPU,
- temperatur,
- zużycia RAM-u,
- runtime'owych parametrów kernela.

Celem jest wykrywanie **fizycznej zmiany sprzętu**, a nie normalnych zmian systemu.

---

# Walidacja baseline

`enroll` nie zapisze baseline, jeżeli podstawowe dane są niekompletne.

Przykładowo pusty:

```json
"cpu": {}
```

nie powinien zostać zaakceptowany jako prawidłowy fingerprint.

Baseline jest dodatkowo zapisywany przez plik tymczasowy i atomowe `os.replace()`, dzięki czemu przerwane zapisywanie nie powinno pozostawić połowy JSON-a.

---

# Ograniczenia bezpieczeństwa

To jest **tamper/integrity checker**, a nie TPM ani pełny root-of-trust.

Nie chroni przed atakującym, który ma pełny dostęp `root` i może dowolnie modyfikować:

```text
/usr/local/bin/t440p-integrity
/etc/systemd/system/t440p-integrity.service
/var/lib/t440p-integrity/baseline.json
```

Projekt jest przeznaczony głównie do wykrywania nieautoryzowanych **fizycznych zmian hardware'u**.

Może być dodatkowo używany razem z fizycznymi plombami/tamper seals na obudowie.

---

# Struktura repozytorium

```text
t440p-integrity/
├── t440p-integrity
├── t440p-integrity-shell-alert
├── t440p-integrity.service
├── install.sh
└── README.md
```

---

# Test przed publikacją

Sprawdzenie składni Pythona:

```bash
python3 -m py_compile t440p-integrity
```

Sprawdzenie skryptów Bash:

```bash
bash -n install.sh
bash -n t440p-integrity-shell-alert
```

Sprawdzenie usługi systemd:

```bash
systemd-analyze verify t440p-integrity.service
```

Test funkcjonalny:

```bash
sudo t440p-integrity enroll
sudo t440p-integrity check
```

Powinno zakończyć się:

```text
✓ Hardware integrity OK
```

Po fizycznej zmianie monitorowanego sprzętu `check` powinien zwrócić:

```text
⚠ HARDWARE INTEGRITY FAILURE
```

---

# License

Licensed under the **SpecialMartinek Attribution License**.

See [`LICENSE`](LICENSE) for the full license text.

Public distributions and substantial derivative works are subject to the attribution requirements described in the license.
