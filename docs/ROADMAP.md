# NanoQL Roadmap

## Français

### Principes

NanoQL vise une reproduction matérielle fidèle du Sinclair QL, complétée par les fonctions pratiques du core QL MiSTer. Les fonctions destinées à l'utilisateur doivent être accessibles depuis le menu overlay ou l'outil Python NanoQL, avec des valeurs par défaut sûres et aussi peu d'étapes manuelles que possible.

Les ROM et firmwares dont la redistribution n'est pas clairement autorisée ne doivent pas être publiés. L'assistant de configuration doit les demander à l'utilisateur, les vérifier et générer localement les fichiers nécessaires.

### Contraintes actuelles

- FPGA : 16 814 / 20 736 cellules logiques utilisées (82 %), dont 15 736 LUT et 7 552 registres.
- BSRAM : 21 / 46 blocs utilisés (46 %), dont les tampons sectoriels QL-SD et Microdrive et la ROM QSound optionnelle.
- SDRAM : 8 Mo disponibles, avec 128, 640 ou 896 Kio présentés comme RAM QL selon le réglage OSD.
- Domaine système : 48 MHz, avec une Fmax estimée de 50,877 MHz.
- HDMI : 720p50 à cadence rapprochée du QL et 720p60 de compatibilité avec audio PCM 48 kHz fonctionnel.

Le pourcentage de LUT restant ne suffit pas à garantir toutes les extensions. La migration de la ROM QL dynamique vers une zone réservée de la SDRAM a toutefois libéré 32 blocs BSRAM pour les ROM et tampons des fonctions suivantes. La fréquence du domaine système devient maintenant la contrainte principale pour les modes CPU rapides.

### Ordre de développement recommandé

#### 1. Fondation mémoire et configuration OSD

- Conserver la ROM QL chargée depuis la microSD dans sa zone SDRAM réservée.
- Réserver une carte SDRAM documentée pour la RAM QL, les ROM système, la ROM Gold Card et les futurs tampons.
- Étendre le canal de configuration Companion/FPGA pour transporter proprement les réglages RAM, CPU, OS, QL-SD et RTC.
- Le firmware IPC 8049 est désormais séparé du bitstream, chargé depuis la microSD et sélectionnable dans l'OSD entre les variantes Sinclair standard et Hermes.
- Les ROM QL et IPC n'ont aucun nom imposé. Sans configuration, l'écran de démarrage demande de sélectionner les deux fichiers dans l'OSD ; l'IPC accepte directement le binaire brut ou Intel HEX vérifié matériellement.
- Proposer `128 Kio`, `640 Kio` et `896 Kio` dans le menu ; ajouter `4096 Kio` uniquement avec l'implémentation Gold Card.
- Reprendre le décodage mémoire et les masques d'adresses de QL_MiSTer.
- Appliquer les changements matériels au reset et les conserver dans `nanoql.ini`.

Premier objectif vérifiable : QDOS doit démarrer de façon répétable avec 128 Kio puis 896 Kio, détecter la bonne quantité de mémoire et réussir un test intégral de la RAM sans régression vidéo ou clavier.

#### 2. RTC

- Transmettre un timestamp au ZX8302 au démarrage, comme le fait QL_MiSTer.
- Conserver ensuite l'heure avec le compteur matériel du core.
- Permettre la synchronisation depuis NanoQL Link et, plus tard, éventuellement par NTP.
- Afficher clairement dans l'OSD si l'heure n'a pas encore été synchronisée.

La Tang Nano 20K ne possédant pas de pile RTC, une heure absolue correcte après une coupure complète nécessite une source externe telle que le PC, le réseau ou un module RTC optionnel.

#### 3. Vitesses CPU

- `QL`, `16 MHz` et `24 MHz` sont disponibles et commutables à chaud dans l'OSD.
- Le domaine système à 48 MHz conserve les cadences natives des périphériques et fournit les deux phases requises par fx68k pour un CPU à 24 MHz.
- Le mode `42 MHz` reste à étudier avec une architecture ou un cœur CPU capable de fermer les timings à 84 MHz.
- Conserver la contention vidéo originale uniquement en mode `QL` et dans les 128 Kio de DRAM interne à `$20000-$3FFFF` ; ne pas ralentir la RAM d'extension avec les accès vidéo du ZX8301.
- Valider QDOS, les interruptions, le clavier, le son et la SDRAM à chaque vitesse.

Le mode 42 MHz de QL_MiSTer requiert un événement Phi1/Phi2 à chaque cycle d'un domaine à 84 MHz. Cette fréquence dépasse la fermeture temporelle actuelle du GW2AR-18 ; NanoQL ne présente donc pas un faux mode 42 MHz qui serait instable ou plus lent que son libellé.

#### 4. Gold Card et SMSQ/E

- Activer automatiquement le mode Gold Card lorsque 4 Mo de RAM sont sélectionnés.
- Porter le ROM shadow, les fenêtres RAM supplémentaires, les registres Gold Card et le décodage d'adresses de QL_MiSTer.
- Charger une ROM de démarrage « MiSTer Gold Card » compatible TK2 depuis la microSD.
- Permettre la sélection de QDOS, Minerva ou SMSQ/E depuis l'OSD, avec validation de taille et reset automatique.

La ROM Gold Card ne sera incluse au dépôt que si sa licence de redistribution est explicitement compatible. Dans le cas contraire, l'outil de configuration la préparera localement à partir d'un fichier fourni par l'utilisateur.

#### 5. QL-SD et images QXL.WIN

- `qlromext`, la carte SD virtuelle et le transport sectoriel de QL_MiSTer sont portés.
- Un fichier `QXL.WIN` de la microSD peut être monté depuis le sélecteur `QL-SD image` de l'OSD.
- La lecture d'une image `QXL.WIN` avec le pilote QL-SD 1.09 est validée physiquement.
- Valider l'écriture, la protection en écriture, le démontage propre et le changement dynamique d'image.
- Prévoir une récupération sûre après retrait ou erreur de fichier.

Le support d'une vraie seconde carte QL-SD nécessitera un connecteur microSD supplémentaire sur un PCB externe. La carte Tang Nano 20K seule permet en priorité les images QXL.WIN stockées sur sa microSD intégrée.

#### 6. Outils USB et installation

- Le chargement de sources SuperBASIC par clavier distant est disponible comme outil expérimental ; QL-SD est le chemin fiable pour les programmes.
- Les commandes NanoQL Link de liste, envoi, téléchargement, création de dossier et suppression sont disponibles pour `NanoQL/Drive1`.
- Les uploads utilisent un fichier temporaire, une vérification de taille et CRC32, puis un renommage final ; le transport a été validé physiquement sans reconnexion USB.
- Le chemin matériel `MDV1_`, `DIR`, `LOAD` et `LRUN` est validé physiquement en lecture.
- Le BL616 convertit de façon autonome un dossier de `NanoQL/Microdrives` en image QLAY depuis l'overlay, sans mode développeur. La conversion, le montage, `DIR`, `LOAD` et `LRUN` sont validés physiquement dans les modes CPU QL et 16 MHz.
- Les commandes `WRITE` et `ERASE` du ZX8302, les tampons modifiables, la normalisation QLAY et la persistance dans `MDV1.mdv` sont validés physiquement, y compris après reset et aux deux vitesses CPU actuelles.
- Le flux matériel corrige aussi à la volée le checksum nul du secteur de carte et les motifs de fin de secteur absents de certaines images QLAY créées pour Q-emuLator.
- Le mode Microdrive authentique reste le réglage par défaut. Un mode Turbo optionnel porte simultanément le CPU et le flux de bande à leur cadence 24 MHz validée pendant la sélection du lecteur, sans modifier le rapport de polling attendu par QDOS.
- L'assistant Tkinter distingue la première installation de la mise à jour et enregistre leur progression. Leur première étape télécharge le package complet de la dernière release GitHub, vérifie son SHA-256, l'extrait dans un cache utilisateur et sélectionne automatiquement les firmwares 3921/3923. La microSD, le firmware BL616 NanoQL et le FPGA suivent dans l'ordre requis. L'assistant regroupe aussi le clavier distant, la synchronisation MDV, l'injection de programme et le débogage sous NanoQL Link, avec une activation S1 unique après le démarrage.
- Au démarrage, l'assistant vérifie silencieusement la dernière release. Après téléchargement et validation du package complet, il peut remplacer de façon transactionnelle ses propres scripts et les outils NanoQL Link, restaurer les anciens fichiers en cas d'échec et redémarrer sans perdre l'INI utilisateur.
- Le guide d'installation documente Windows, macOS et Linux sans présenter FlashCube comme multiplateforme.
- Ajouter ensuite une resynchronisation sûre des modifications de l'image vers le dossier source.
- Le flash BL616 natif est intégré à l'assistant Python sous Windows, Linux et macOS avec l'outil UART officiel de Bouffalo Lab ; il reste à valider physiquement sur chaque système et révision.
- Détecter la révision 3921/3923 et vérifier le firmware après programmation.
- Garder une procédure de récupération explicite ; l'entrée dans le bootloader BL616 pourra toujours nécessiter le bouton `UPDATE`.
- La programmation directe de la SRAM et de la Flash FPGA par NanoQL Link est validée sur révision 3923. L'installation et les mises à jour utilisent d'abord le firmware BL616 NanoQL, puis programment le FPGA ; le profil Sipeed reste réservé à la récupération JTAG externe.
- NanoQL Link fige désormais le fx68k sans reset entre deux cycles externes et expose matériellement D0-D7, A0-A7, USP, SSP, PC de prélecture, IR, SR et les flags. Les opérations RAM peuvent être composées autour de cet état puis reprendre exactement les phases conservées.
- NanoQL Link lit aussi la ROM système chargée en SDRAM, capture une plage configurable autour du PC, exporte la ROM ou la RAM en binaire/hexadécimal/désassemblage et peut redémarrer proprement le 68000 à un couple PC/SSP choisi. Les registres restent volontairement non modifiables à chaud tant qu'un arrêt garanti sur une frontière d'instruction n'existe pas. Les uploads MDV possèdent des délais d'inactivité bornés dans le client et l'Assistant.
- Le rapport USB « toutes touches relâchées » conserve la durée minimale d'une frappe déjà reconnue : les appuis courts ne disparaissent plus avant le scan de l'IPC, tandis qu'une touche dont le relâchement aurait été perdu est encore retirée automatiquement.

#### 7. Capture d'écran et vidéo

- Implémenté : capture PNG sur PC/Mac par NanoQL Link, depuis **Contrôle à distance** ou `screenshot`. Tampon dédié de 32 Kio dans la SDRAM, sans arrêt CPU ; les entrées du clavier distant sont suspendues uniquement pendant le transfert. Décodage PNG côté Python, modes 4/8 et phase de flash, sans overlay. Correction de géométrie 1024 × 698 identique au mode HDMI Sharp ; option `--native` pour les pixels bruts 512 × 256.
- Implémenté : capture autonome depuis l'OSD vers `NanoQL/Screenshots` sur la microSD, au format PNG 1024 × 698 corrigé et sans overlay.
- Étudier ensuite un enregistrement vidéo palettisé à débit réduit.

La capture d'écran est réaliste. La vidéo est un objectif expérimental : elle dépend du débit FPGA/BL616/microSD, de la contention avec QL-SD et de la possibilité de conserver des trames cohérentes sans perturber le QL.

### Autres fonctions souhaitables

- Le ZX8301 unifié est validé sur Tang Nano 20K : MC_STAT, PAL/NTSC, HBL/VBL, HSYNC/VSYNC, interruption de trame et clignotement suivent la trame QL native indépendamment du HDMI.
- Depuis la v0.3.12 : lissage et scanlines HDMI, correction du clignotement en mode 8 et pause sonore avec reprise sans réinitialisation.
- Le ZX8302 mémorise le front VSYNC jusqu'à l'acquittement du 68000 et la contention vidéo reste active avec un Microdrive monté en mode `QL`, conformément à QL_MiSTer et au budget CPU du matériel original.
- La contention effective du pont fx68k/SDRAM et la priorité CPU face au préchargement HDMI sont validées physiquement avec Kizuna en profil QL 128 Kio : plus de carrés transitoires ni de sous-alimentation magenta, et transition fractales/textes proche de l'enregistrement sur QL réel.
- Deux instantanés complets de 32 Kio en haut de la SDRAM découplent maintenant le raster QL du HDMI. Une page n'est publiée qu'après sa copie intégrale, l'ancien tampon reste protégé jusqu'à l'acquittement du début de trame HDMI, et la copie de fond cède toujours la SDRAM au CPU afin de préserver le Microdrive Turbo.
- Mesurer ultérieurement VBL, VSYNC, contention et accès mémoire sur un QL réel avec un analyseur logique afin de dépasser la fidélité fonctionnelle actuelle et de valider les écarts électriques restants.
- Remplacer progressivement les autres approximations restantes par les chemins fidèles de QL_MiSTer.
- Resynchroniser de façon optionnelle les modifications d'une image Microdrive vers son dossier source.
- Joystick USB et clavier sur hub validés avec une Firestorm sur révision 3923. Reste à tester deux manettes physiques simultanément et à ajouter les entrées GPIO du futur PCB.
- Exposer les ports série QL par USB CDC lorsque cela peut être fait fidèlement.
- Ajouter un écran de diagnostic OSD pour RAM, ROM, IPC, SDRAM, QL-SD et firmware Companion.
- Ajouter des profils de configuration exportables afin de partager facilement une combinaison ROM, RAM, CPU, vidéo et disque.
- L'extension QSound optionnelle est intégrée et validée physiquement : ROM de 8 Kio depuis la microSD, décodage `$C0000-$C3FFF`, MC6821, AY-3-8910 à 0,75 MHz, mixage HDMI et sélection persistante depuis l'overlay.
- Le téléchargeur reproductible de QSoundZ vérifie l'archive freeware, extrait son image Microdrive et peut la copier directement sur la microSD sans publier de logiciel tiers dans NanoQL.
- Étudier un mode vidéo Q60 optionnel en SDRAM, sans modifier le mode QL fidèle par défaut ; valider d'abord la carte mémoire, les registres et la bande passante du framebuffer 16 bits.

### Parité matérielle étendue

Les fonctions de Q-emuLator constituent une cible de compatibilité utile, mais NanoQL doit conserver comme priorité un chemin QL déterministe et mesurable. Les extensions seront optionnelles et ne remplaceront jamais le profil matériel original.

- Priorité haute : QIMI/souris USB, joysticks, resynchronisation Microdrive, accès aux fichiers hôte via le BL616, RAM disk, pas-à-pas/points d'arrêt du débogueur 68000 et ports série USB CDC.
- Priorité moyenne : QL Sampled Sound System, imprimante parallèle virtuelle et extraction contrôlée des paquets ZIP/QLPAK vers une image QDOS.
- Priorité avancée : Gold Card/SMSQ/E, Aurora et modes vidéo Q40/Q60. Les framebuffers tiennent dans 8 Mio, mais les modes 1024 pixels 16 bits exigent une hausse importante de la bande passante SDRAM.
- Priorité expérimentale : TCP/IP par le BL616, de préférence derrière une interface QL documentée ou un lien série/SLIP afin de ne pas contourner QDOS de manière opaque.

### Prochaine étape retenue

Valider l'écriture QL-SD, puis poursuivre les mesures matérielles comparatives du ZX8301 et du ZX8302.

## English

### Principles

NanoQL aims to reproduce Sinclair QL hardware faithfully while adding the practical features available in the MiSTer QL core. User-facing features should be available through the overlay menu or the NanoQL Python tool, with safe defaults and as few manual steps as possible.

ROMs and firmware without explicit redistribution permission must not be published. The setup assistant should request them from the user, validate them, and generate the required local files.

### Current constraints

- FPGA: 16,782 / 20,736 logic cells used (81%), including 15,706 LUTs and 7,550 registers.
- BSRAM: 21 / 46 blocks used (46%), including QL-SD and Microdrive sector buffers and the optional QSound ROM.
- SDRAM: 8 MiB available, exposing 128, 640, or 896 KiB as QL RAM according to the OSD setting.
- System domain: 48 MHz, with an estimated Fmax of 50.877 MHz.
- HDMI: working QL-matched 720p50 and compatibility 720p60 output with 48 kHz PCM audio.

The remaining LUT percentage alone does not guarantee that every extension will fit. Moving the dynamic QL ROM to a reserved SDRAM area has nevertheless freed 32 BSRAM blocks for future ROMs and buffers. System-domain timing is now the main constraint for faster CPU modes.

### Recommended development order

#### 1. Memory and OSD configuration foundation

- Keep the microSD-loaded QL ROM in its reserved SDRAM area.
- Define and document an SDRAM map for QL RAM, system ROMs, Gold Card ROM, and future buffers.
- Extend the Companion/FPGA configuration channel for RAM, CPU, OS, QL-SD, and RTC settings.
- The 8049 IPC firmware is now separate from the bitstream, loaded from microSD, and selectable in the OSD between standard Sinclair and Hermes variants.
- QL and IPC ROM filenames are unrestricted. Without saved configuration, the startup screen asks for both files through the OSD; IPC accepts raw binary or hardware-validated Intel HEX directly.
- Provide `128 KiB`, `640 KiB`, and `896 KiB` in the menu; add `4096 KiB` only with the Gold Card implementation.
- Port QL_MiSTer's memory decoding and address masks.
- Apply hardware changes on reset and persist them in `nanoql.ini`.

First acceptance target: QDOS must boot repeatedly with 128 KiB and then 896 KiB, report the correct memory size, and pass a complete RAM test without video or keyboard regressions.

#### 2. RTC

- Send a startup timestamp to the ZX8302 as QL_MiSTer does.
- Keep time with the core's hardware counter afterward.
- Support synchronization from NanoQL Link and optionally NTP later.
- Clearly show an unsynchronized clock state in the OSD.

The Tang Nano 20K has no battery-backed RTC. Correct absolute time after complete power loss therefore requires an external source such as the PC, network, or an optional RTC module.

#### 3. CPU speeds

- `QL`, `16 MHz`, and `24 MHz` are available and live-switchable in the OSD.
- The 48 MHz system domain preserves native peripheral rates and supplies the two fx68k phases required for a 24 MHz CPU.
- A `42 MHz` mode still requires an architecture or CPU core that closes timing at 84 MHz.
- Keep original video contention only in `QL` mode and within the internal 128 KiB DRAM at `$20000-$3FFFF`; expansion RAM must not inherit ZX8301 video waits.
- Validate QDOS, interrupts, keyboard, audio, and SDRAM at every speed.

QL_MiSTer's 42 MHz mode needs one Phi1/Phi2 event on every cycle of an 84 MHz domain. That exceeds the current GW2AR-18 timing closure, so NanoQL does not expose a misleading 42 MHz setting that would be unstable or slower than advertised.

#### 4. Gold Card and SMSQ/E

- Enable Gold Card mode automatically when 4 MiB RAM is selected.
- Port QL_MiSTer's ROM shadow, extra RAM windows, Gold Card registers, and address decoding.
- Load a TK2-compatible "MiSTer Gold Card" boot ROM from microSD.
- Select QDOS, Minerva, or SMSQ/E from the OSD with size validation and automatic reset.

The Gold Card ROM will only be committed if its redistribution license is explicitly compatible. Otherwise, the setup tool will prepare it locally from a user-supplied file.

#### 5. QL-SD and QXL.WIN images

- QL_MiSTer's `qlromext`, virtual SD card, and sector transport are ported.
- A microSD `QXL.WIN` file can be mounted from the OSD `QL-SD image` selector.
- Reading a `QXL.WIN` image with QL-SD driver 1.09 is physically validated.
- Validate writes, write protection, clean unmount, and dynamic image changes.
- Recover safely from file removal and I/O errors.

A real secondary QL-SD card requires an additional microSD connector on an external PCB. The standalone Tang Nano 20K can primarily support QXL.WIN images stored on its integrated microSD.

#### 6. USB tools and installation

- Remote-keyboard SuperBASIC loading is available as an experimental tool; QL-SD is the reliable program path.
- NanoQL Link list, upload, download, directory creation, and delete commands are available for `NanoQL/Drive1`.
- Uploads use a temporary file, size and CRC32 verification, then a final rename; the transport has been physically validated without USB reconnections.
- The hardware `MDV1_` path, `DIR`, `LOAD`, and `LRUN` are physically validated for reads.
- The BL616 autonomously converts a folder under `NanoQL/Microdrives` to a QLAY image from the overlay without development mode. Conversion, mounting, `DIR`, `LOAD`, and `LRUN` are physically validated in both QL and 16 MHz CPU modes.
- ZX8302 `WRITE` and `ERASE`, writable buffers, QLAY normalization, and persistence to `MDV1.mdv` are physically validated across reset and at both current CPU speeds.
- The hardware stream also repairs the zero map-sector checksum and missing physical sector-tail patterns found in some QLAY images created for Q-emuLator.
- Authentic Microdrive timing remains the default. An optional Turbo mode raises both CPU and tape to their validated 24 MHz cadence while the drive is selected, preserving the polling ratio expected by QDOS.
- The Tkinter assistant distinguishes first installation from update and stores progress for both. Their first step downloads the latest official complete GitHub package, verifies its SHA-256, extracts it to a per-user cache, and selects the matching 3921/3923 firmware automatically. microSD, NanoQL BL616, and FPGA then follow in the required order. The assistant groups remote keyboard, MDV synchronization, program injection, and debugging under NanoQL Link with one S1 activation after startup.
- At startup, the Assistant silently checks the latest release. After downloading and validating a Complete package, it can transactionally replace itself and the NanoQL Link tools, restore the previous files on failure, and restart without losing the per-user INI.
- The installation guide covers Windows, macOS, and Linux without presenting FlashCube as cross-platform.
- Add safe synchronization of image changes back to the source folder afterward.
- Native BL616 flashing is integrated into the Python assistant on Windows, Linux, and macOS through Bouffalo Lab's official UART tool; physical validation remains required on each operating system and board revision.
- Detect revisions 3921/3923 and verify firmware after programming.
- Keep an explicit recovery path; entering the BL616 bootloader may still require the `UPDATE` button.
- Direct FPGA SRAM and configuration-Flash programming through NanoQL Link is physically validated on revision 3923. Normal installation and update use NanoQL BL616 first and reserve Sipeed/JTAG for recovery.
- NanoQL Link now freezes fx68k without reset between external bus cycles and directly exposes D0-D7, A0-A7, USP, SSP, prefetch PC, IR, SR, and flags. RAM operations can be composed around that snapshot before resuming the preserved phase state.
- NanoQL Link also reads the SDRAM-backed system ROM, captures a configurable range around PC, exports ROM or RAM as binary/hex/disassembly, and can cleanly restart the 68000 at a chosen PC/SSP pair. Registers intentionally remain non-editable until the core can guarantee a halt at an instruction boundary. MDV uploads have bounded inactivity timeouts in both the client and Assistant.
- The authoritative USB all-released report now preserves the minimum hold time of a recognized press: short presses remain visible to the slower IPC scan, while a lost key-up is still repaired automatically.

#### 7. Screenshot and video capture

- Implemented: PNG screenshots on PC/Mac via NanoQL Link, through **Remote control** or `screenshot`. A dedicated 32 KiB SDRAM buffer avoids halting the CPU; remote keyboard input is paused only during transfer. Python handles PNG encoding, modes 4/8 and flash phase, without overlay. Corrected 1024 x 698 geometry matches HDMI Sharp; `--native` exports raw 512 x 256 pixels.
- Implemented: autonomous OSD capture to `NanoQL/Screenshots` on microSD as an aspect-corrected 1024 x 698 PNG without the overlay.
- Investigate reduced-rate paletted video recording afterward.

Screenshots are realistic. Video recording is experimental because it depends on FPGA/BL616/microSD throughput, contention with QL-SD, and coherent capture without disturbing the QL.

### Other useful features

- The unified ZX8301 is validated on Tang Nano 20K: MC_STAT, PAL/NTSC, HBL/VBL, HSYNC/VSYNC, frame interrupt, and flashing follow the native QL raster independently of HDMI.
- Since v0.3.12: HDMI smoothing and scanlines, corrected mode 8 flashing, and audio pause/resume without a reset.
- ZX8302 latches the VSYNC edge until the 68000 acknowledges it, and video contention remains active with a mounted Microdrive in `QL` mode, matching QL_MiSTer and the original hardware CPU budget.
- Effective fx68k/SDRAM bridge contention and CPU priority over HDMI prefetch are physically validated with Kizuna in the QL 128 KiB profile: no transient squares or magenta underflow, and a fractal-to-text transition close to the real-QL recording.
- Two complete 32 KiB snapshots in high SDRAM now decouple the QL raster from HDMI. A page is published only after a complete copy, the old buffer remains protected until HDMI acknowledges its frame start, and background copying always yields SDRAM to the CPU so Microdrive Turbo timing is preserved.
- Later measure VBL, VSYNC, contention, and memory accesses on a physical QL with a logic analyzer to move beyond current functional fidelity and validate the remaining electrical differences.
- Progressively replace the remaining approximations with faithful QL_MiSTer paths.
- Optionally synchronize changes from a Microdrive image back to its source folder.
- USB joystick and hub keyboard validated with a Firestorm on revision 3923. Test two physical controllers simultaneously and add GPIO inputs for the future carrier PCB.
- Expose QL serial ports over USB CDC where this can be implemented faithfully.
- Add an OSD diagnostics page for RAM, ROM, IPC, SDRAM, QL-SD, and Companion firmware.
- Add exportable profiles combining ROM, RAM, CPU, video, and disk settings.
- The optional QSound expansion is implemented and physically validated: microSD-loaded 8 KiB ROM, `$C0000-$C3FFF` decode, MC6821, 0.75 MHz AY-3-8910, HDMI mixing, and persistent overlay selection.
- The reproducible QSoundZ downloader verifies the freeware archive, extracts its Microdrive image, and can copy it directly to microSD without publishing third-party software in NanoQL.
- Investigate an optional SDRAM-backed Q60 video mode without changing the faithful default QL mode; validate its memory map, registers, and 16-bit framebuffer bandwidth first.

### Extended hardware parity

Q-emuLator's feature set is a useful compatibility target, but NanoQL must prioritize a deterministic, measurable QL hardware path. Every extension remains optional and never replaces the original-machine profile.

- High priority: QIMI/USB mouse, joysticks, Microdrive resynchronization, BL616 host-file access, RAM disk, 68000 debugger stepping/breakpoints, and USB CDC serial ports.
- Medium priority: QL Sampled Sound System, virtual parallel printer, and controlled ZIP/QLPAK extraction into a QDOS image.
- Advanced priority: Gold Card/SMSQ/E, Aurora, and Q40/Q60 video modes. Their framebuffers fit in 8 MiB, but 1024-pixel 16-bit modes require substantially more SDRAM bandwidth.
- Experimental priority: TCP/IP through the BL616, preferably behind a documented QL device or serial/SLIP link rather than an opaque QDOS bypass.

### Selected next step

Validate QL-SD writes, then continue comparative hardware measurements of the ZX8301 and ZX8302.
