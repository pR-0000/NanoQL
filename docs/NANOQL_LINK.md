# NanoQL Link v1

## Français

NanoQL Link est l'interface de développement direct du core. Elle permet d'arrêter le fx68k, d'écrire un programme dans les 128 Kio de RAM du QL, puis de le démarrer avec un pointeur de pile et un compteur ordinal choisis par le développeur. Ce premier mode est volontairement bare-metal : il ne dépend ni de SuperBASIC, ni des microdrives, ni des structures internes d'une version particulière de QDOS.

Le transport suit ce chemin : PC en USB CDC, BL616, SPI interne cible 4, arbitre SDRAM, puis fx68k. Le firmware BL616 unifié démarre normalement en mode USB hôte pour le clavier. Un appui sur S1 après la configuration du FPGA, y compris lorsque QDOS fonctionne déjà, déconnecte le clavier USB hôte et fait apparaître le port série `NanoQL Link`. Le FPGA, QDOS, la SDRAM, la microSD et l'overlay ne sont pas réinitialisés. La tâche Companion continue de servir la microSD et les images QL-SD avec une priorité inférieure à NanoQL Link. Le clavier distant prend alors le relais.

S1 est aussi la broche MODE0 du FPGA Gowin. Ne le maintenez pas pendant la mise sous tension. Appuyez brièvement sur S1 seulement après l'apparition de l'image HDMI ou l'allumage des LED NanoQL. S2 n'est pas utilisé par NanoQL Link.

Ce mode CDC n'est pas le périphérique double canal `SIPEED USB Debugger` du firmware FPGA Partner officiel et ne peut donc pas être utilisé directement par Gowin Programmer. NanoQL Link dispose toutefois de ses propres commandes pour programmer directement la SRAM et la Flash de configuration du FPGA. Le profil Sipeed officiel ne sert plus qu'à la récupération ou aux outils JTAG externes.

Carte mémoire v1 :

- ROM système accessible en lecture pour le débogage : `0x000000` à `0x00ffff`.
- RAM accessible : `0x020000` à `0x03ffff`.
- Adresse de chargement conseillée : `0x030000`.
- Pile conseillée : `0x03fff0`.
- La mémoire écran QL commence à `0x020000`.
- Les adresses et les données suivent l'ordre big-endian du 68000.

Commandes SPI de la cible 4 :

- `00` : état et signature `NQL1`.
- `01` : gel de l'état courant du 68000.
- `02 A2 A1 A0 LEN DATA...` : écriture de 1 à 8 octets.
- `03 SSP[31:0] PC[31:0]` : installation des vecteurs et exécution.
- `04` : désactivation des vecteurs injectés et redémarrage de QDOS.
- `05 KEY` : événement clavier HID distant.
- `06 A2 A1 A0 LEN` : demande de lecture de 1 à 8 octets.
- `07` : récupération du résultat de lecture.
- `0D` : reprise exacte du 68000 gelé, sans reset.

Le script PC est `tools/nanoql_link.py`. Le firmware unifié est construit à partir des sources de `firmware/bl616/nanoql_companion` pour les révisions 3921 et 3923.

L'assistant `tools/nanoql_setup.pyw` expose ces fonctions dans l'onglet **Binary injection** et conserve les chemins ainsi que les adresses dans son fichier INI utilisateur. Il permet également de redémarrer QDOS sans couper l'alimentation.

### Premier essai matériel

1. Flashez une fois le firmware BL616 NanoQL unifié correspondant à la révision de la carte.
2. Démarrez normalement NanoQL et attendez QDOS.
3. Reliez l'USB-C de la carte au PC avec un câble de données, attendez le démarrage du FPGA, puis appuyez brièvement sur S1.
4. Attendez l'apparition du port série `NanoQL Link`, puis exécutez `python tools/nanoql_link.py --port COMx status`.
5. Utilisez `python tools/nanoql_link.py --port PORT keyboard` pour le clavier distant ou `python tools/nanoql_link.py --port PORT demo` pour la mire bare-metal. Le mode `auto`, utilisé par défaut, lit directement le réglage `Keyboard > QL ROM keyboard` de l'overlay. Il ne décrit pas la disposition physique du clavier PC : celle-ci est lue par le système d'exploitation et les caractères reçus sont ensuite convertis vers la matrice de la ROM QL. `--ql-layout fr` et `--ql-layout uk` ne servent que d'override de compatibilité. Le clavier distant fonctionne sous Windows, macOS et Linux et maintient les touches dans la matrice QL jusqu'à leur relâchement, ce qui permet les jeux et les appuis simultanés. Sur macOS, autorisez Terminal ou Python dans les réglages de Surveillance de l'entrée et d'Accessibilité si le système le demande.

La démo arrête QDOS, charge un court programme 68000 à `0x030000`, écrit une seule fois une bande verte de 32 lignes au centre de la VRAM, puis s'arrête sur une boucle locale. Elle évite ainsi de saturer l'arbitre SDRAM pendant le balayage HDMI. Utilisez `python tools/nanoql_link.py --port COMx qdos` pour quitter le programme injecté et redémarrer QDOS. Un redémarrage électrique restaure le mode USB hôte normal.

La commande `python tools/nanoql_link.py --port COMx cpu-status` affiche le mode CPU actif et mesure sa fréquence effective. Pour vérifier la stabilité USB sans modifier l'état du QL, exécutez `python tools/nanoql_link.py --port COMx link-stress` ; le test dure 30 secondes par défaut.

### Développement assembleur et débogage

L'exemple reproductible [`examples/asm-hello`](../examples/asm-hello/README.md) assemble un programme avec `vasmm68k_mot`, l'injecte à `$30000` et affiche `HELLO NANOQL` directement dans la VRAM. Il constitue un point de départ minimal pour intégrer compilation et essai physique dans un SDK ou un éditeur.

NanoQL Link propose aussi des opérations de diagnostic composables :

```text
python tools/nanoql_link.py --port COMx diagnose
python tools/nanoql_link.py --port COMx halt
python tools/nanoql_link.py --port COMx registers
python tools/nanoql_link.py --port COMx disassemble --count 12
python tools/nanoql_link.py --port COMx resume
python tools/nanoql_link.py --port COMx dump 0x20000 0x8000 screen.bin --halt --format binary
python tools/nanoql_link.py --port COMx dump 0x30000 0x100 code.txt --halt --format disassembly
python tools/nanoql_link.py --port COMx verify programme.bin --address 0x30000 --halt
python tools/nanoql_link.py --port COMx poke 0x30000 4e 71 4e 71
python tools/nanoql_link.py --port COMx fill 0x24000 256 0xff
```

`peek` et `watch` lisent la mémoire en direct sans arrêter le QL. `registers` arrête le fx68k entre deux cycles de bus et expose directement D0-D7, A0-A7, USP, SSP, le PC interne de prélecture, l'instruction courante, le SR et les flags T/S/I/X/N/Z/V/C. Il affiche également les octets bruts et le désassemblage MC68000 près de l'instruction courante. `disassemble --count N` fournit cette vue seule. Le décodeur Capstone est installé automatiquement lors de la première utilisation. Les lectures du débogueur couvrent la ROM système de 64 Kio et la RAM QL de base. Le CPU reste arrêté pour permettre `dump`, `poke` ou `fill`; ajoutez `--resume` à `registers` ou `disassemble` pour reprendre automatiquement s'il fonctionnait auparavant. `dump --halt` et `verify --halt` figent brièvement le CPU pour obtenir un instantané cohérent, puis reprennent exactement son état antérieur. `poke` et `fill` font de même autour d'une écriture vérifiée ; ajoutez `--leave-halted` pour inspecter avant reprise. `upload` charge et vérifie un binaire en laissant le CPU arrêté, puis `run --pc ADRESSE --stack ADRESSE` le démarre séparément. `qdos` reste la sortie de secours qui réinitialise le QL.

Le PC exposé est celui du pipeline matériel fx68k et peut donc se trouver en avance sur l'opcode visible dans `IR`, comme sur un vrai 68000 avec prélecture. NanoQL Link recherche l'opcode `IR` le plus proche avant ce PC et marque cette adresse par `>`. Les instructions suivant cette adresse sont exactes ; celles affichées avant sont une reconstruction heuristique, car le MC68000 utilise des instructions de longueur variable et ne fournit pas leurs limites en remontant la mémoire. Le pas-à-pas par instruction et les points d'arrêt matériels ne sont pas encore implémentés.

Dans l'Assistant, le port série est choisi une seule fois au-dessus des sous-onglets de **NanoQL Link**. Son sous-onglet **Débogueur** conserve la dernière capture des registres et flags dans des champs en lecture seule mais copiables. Ses deux vues synchronisées séparent les adresses et opcodes bruts du désassemblage lisible. Par défaut, la capture demande 20 instructions avant et 20 après le PC ; ces deux valeurs et une adresse de code facultative sont réglables.

L'interface regroupe séparément les registres de données, d'adresses et l'état du processeur, avec chaque groupe présenté sur une seule ligne et des champs monospace dimensionnés pour afficher leurs huit chiffres. Le guide illustré complet de la Tang Nano reste visible à droite des contrôles de connexion, tandis que les sous-onglets NanoQL Link occupent toute la largeur en dessous. Le journal inférieur peut être masqué ou redimensionné avec sa barre de séparation ; sa visibilité et sa hauteur sont conservées dans les paramètres utilisateur. Les listes de code gardent leur propre défilement, y compris lorsque la fenêtre entière doit défiler sur un petit écran.

La section mémoire exporte n'importe quelle plage valide de ROM système ou de RAM QL sous forme binaire, hexadécimale ou désassemblée. Le format désassemblé ne contient que les instructions lisibles, chacune précédée d'une tabulation, sans adresses ni opcodes bruts, afin de pouvoir être copié directement dans un source assembleur ; utilisez le format hexadécimal pour conserver les octets. **Redémarrer le CPU au PC** réinitialise proprement le cœur 68000 avec le PC et le SSP choisis ; l'adresse peut se trouver dans la ROM système ou la RAM QL de base. Il ne s'agit pas d'une modification à chaud : l'état interne, les registres et l'instruction partiellement exécutée sont réinitialisés. Modifier arbitrairement D0-D7, A0-A7, SR ou PC pendant une pause entre deux cycles de bus ne serait pas matériellement sûr, car fx68k peut se trouver au milieu d'une instruction ; l'Assistant les laisse donc volontairement en lecture seule.

Le protocole interroge une signature de capacités explicite : si le bitstream actif est trop ancien pour lire la ROM, l'outil demande de programmer le nouveau `.fs` au lieu de renvoyer un code d'état ambigu.

### Captures PNG sur ordinateur

Lorsque le clavier distant est actif, **F11** enregistre aussi une capture PNG, **F12** ouvre l'overlay et **F6** rend la main à l'ordinateur. Un appui prolongé sur F11 ne produit qu'une capture. Choisissez le dossier des captures avant de démarrer le clavier distant ; relancez ce dernier si vous changez de dossier. Sur certains Mac ou portables, utilisez **Fn + F11** pour transmettre la touche F11 plutôt que sa fonction système.

Depuis le terminal : `python tools/nanoql_link.py --port COMx keyboard --screenshot-folder captures`. Sans cette option, F11 utilise le dossier `Pictures/NanoQL` de votre compte utilisateur. Ce raccourci concerne le clavier distant du PC/Mac, pas le clavier USB branché au hub du Tang Nano.

Dans **NanoQL Link > Contrôle à distance**, choisissez le **Dossier des captures**, puis **Capturer l'écran (PNG)**. Le dossier est mémorisé dans le fichier INI de l'assistant. Chaque capture crée un fichier `NanoQL-<date>-<heure>-<identifiant>.png` sans écraser les précédents. Le clavier distant peut rester connecté : ses entrées sont temporairement suspendues pendant le transfert, puis reprises automatiquement.

En ligne de commande : `python tools/nanoql_link.py --port COMx screenshot captures` (sur macOS/Linux, remplacez `COMx` par le port détecté ou omettez `--port`). Le bitstream FPGA doit prendre en charge cette fonction ; aucun nouveau firmware BL616 n'est requis.

Le FPGA copie le dernier instantané QL complet dans un tampon SDRAM réservé de 32 Kio, à l'adresse physique `$7D8000`. Ce tampon est indépendant des deux tampons HDMI et de la RAM visible du QL. Le CPU n'est ni arrêté ni réinitialisé ; la publication vidéo peut être retardée pendant cette copie ponctuelle, puis l'affichage continue pendant le transfert USB. Les couleurs sont converties en PNG sur l'ordinateur avec la bibliothèque standard Python. Le PNG de 1024 × 698 reprend la géométrie du mode HDMI **Sharp**, sans lissage ni recadrage, avec la phase de clignotement capturée et sans overlay ni bordures. Cette correction s'applique aux modes QL 4 et 8 et ne nécessite pas de reflasher les firmwares.

Pour conserver les pixels bruts de 512 × 256, destinés au débogage plutôt qu'à un affichage proportionné : `python tools/nanoql_link.py --port COMx screenshot captures --native`. La correction est normalement intégrée aux dimensions du PNG, car certains visualiseurs ignorent les métadonnées de pixels non carrés.

### Captures autonomes sur microSD

Sans ordinateur ni NanoQL Link, ouvrez l'overlay avec **F12** puis choisissez **Screenshot to microSD**. Le BL616 enregistre `NanoQL/Screenshots/NanoQL0001.png`, puis incrémente le numéro sans écraser les captures existantes. Le PNG utilise la même géométrie corrigée 1024 × 698 que la capture PC, sans lissage ni overlay. Laissez la carte alimentée jusqu'au message `[OK] Saved ...`, qui confirme la fermeture correcte du fichier.

La première option de l'overlay affiche explicitement **Execution: Running** ou **Paused**. **F9** change ce même état depuis un clavier USB physique comme depuis le clavier distant. La pause suspend le 68000, l’IPC et QSound. La sortie HDMI reste active mais silencieuse. Appuyez à nouveau sur **F9** pour reprendre le jeu et le son. L’overlay et la microSD restent disponibles. **F6** reste réservé à la sortie du clavier distant, **F11** à sa capture PNG sur le PC et **F12** à l'overlay.

### Utiliser un dossier comme Microdrive

Le chemin recommandé ne nécessite ni NanoQL Link ni connexion au PC. Sur la microSD, créez un sous-dossier par cartouche dans `NanoQL/Microdrives`, par exemple `NanoQL/Microdrives/Benchmark`, puis placez-y les fichiers QL. Dans l'overlay `F12`, choisissez **Build MDV1 from:** puis `Benchmark`. Le BL616 crée `NanoQL/Generated/Benchmark.mdv`, monte cette image QLAY comme `mdv1_` en lecture/écriture et redémarre uniquement le QL.

La commande de développement `mdv-sync` remplace également `MDV1.mdv` et le monte sans réinitialiser QDOS. Dans l'assistant graphique, elle peut être lancée pendant que le clavier distant est actif : le processus clavier libère toutes les touches, effectue lui-même le transfert sur sa session série, puis reprend automatiquement la capture. Il n'est donc plus nécessaire d'arrêter et de relancer le clavier, et deux processus ne se disputent jamais le port NanoQL Link.

Pour seulement copier une image existante sans la monter, utilisez **Envoyer le MDV sans le monter** dans le même onglet ou `python tools/nanoql_link.py --port COMx mdv-put image.mdv`. Le fichier est vérifié puis placé dans `NanoQL/Drive1/Images`. QDOS n'est ni arrêté ni réinitialisé; vous pourrez sélectionner l'image plus tard dans l'overlay.

Les sous-dossiers sont aplatis avec `_` ; `tests/README.md` devient `tests_README_md`. Les noms résultants doivent utiliser des caractères ASCII et tenir sur 36 caractères. La conversion accepte au plus 126 fichiers et huit niveaux de sous-dossiers. Une image QLAY mesure toujours 174 930 octets, mais 253 secteurs de 512 octets seulement sont allouables aux en-têtes et aux données. La condition exacte est `ceil((nombre_fichiers + 1) × 64 / 512) + somme(ceil((taille_fichier + 64) / 512)) <= 253` ; un fichier unique peut donc contenir au plus 128 960 octets. À l'invite QDOS, utilisez `DIR mdv1_`, puis par exemple `LRUN mdv1_programme_bas`.

Les commandes matérielles `WRITE` et `ERASE` du ZX8302 sont prises en charge. Les secteurs modifiés par QDOS sont réécrits dans l'image nommée sous `NanoQL/Generated` ; `SAVE`, la relecture et la persistance après reset sont validés physiquement. Le dossier source n'est pas un partage dynamique et n'est pas modifié. Ne relancez donc pas **Build MDV1 from:** après une sauvegarde importante, car la reconstruction remplace l'image et ses modifications. `SAVE mdv1_TEST_mdv` ajoute un fichier QDOS nommé `TEST_mdv` dans la cartouche ; l'extension apparente fait partie du nom QDOS et ne crée pas une seconde image `TEST.mdv`.

Pour tester l'écriture depuis SuperBASIC, montez d'abord une cartouche créée avec **Build MDV1 from:**, puis saisissez :

```text
100 PRINT "NANOQL MICRODRIVE WRITE OK"
110 PRINT 2+2
SAVE mdv1_write_test_bas
DIR mdv1_
NEW
LRUN mdv1_write_test_bas
```

Le programme doit afficher le texte puis `4`. Après un reset QL, `DIR mdv1_` et `LRUN mdv1_write_test_bas` doivent toujours fonctionner. Après une coupure complète, sélectionnez manuellement `NanoQL/Generated/Benchmark.mdv` dans **Microdrive 1:** avant de refaire le test de lecture, car l'image générée n'est pas remontée automatiquement au démarrage.

### Gérer les fichiers de la microSD en mode développeur

Le dossier utilisateur est `NanoQL/Drive1` sur la microSD. Il est créé automatiquement par l'outil de préparation et peut être rempli directement depuis Windows, Linux ou macOS. En mode NanoQL Link, les mêmes fichiers sont accessibles sans retirer la carte :

```text
python tools/nanoql_link.py --port COMx sd-list
python tools/nanoql_link.py --port COMx sd-put programme_bin
python tools/nanoql_link.py --port COMx sd-get programme_bin
python tools/nanoql_link.py --port COMx sd-mkdir demos
python tools/nanoql_link.py --port COMx sd-delete ancien_bin --yes
```

`sd-put programme_bin demos/programme_bin` utilise un chemin relatif à `NanoQL/Drive1`. Pour envoyer le fichier sous son nom d’origine ailleurs sur la carte, utilisez `sd-put programme_bin --card-folder /` ou `--card-folder /Jeux/Demos`. Dans l’Assistant, ouvrez **NanoQL Link > Microdrive et fichiers microSD**, indiquez le dossier, puis choisissez le fichier. Les dossiers manquants sont créés et un fichier du même nom est remplacé après vérification de la taille et du CRC32. Cette fonction nécessite le firmware BL616 mis à jour. Démontez les images disque avant de les remplacer.

Pour synchroniser directement un dossier du PC sans retirer la carte, utilisez la commande développeur :

```text
python tools/nanoql_link.py --port COMx mdv-sync chemin/vers/dossier --name NANOQL
```

Cette commande de développement expérimentale convertit récursivement le dossier en cartouche QLAY, démonte l'ancienne image, envoie `MDV1.mdv`, la remonte pour la session en cours, puis redémarre uniquement le QL. Elle ne maintient plus le QL en reset pendant le transfert, afin qu'une interruption USB ne puisse pas bloquer la carte. Pour l'usage courant, préférez **Build MDV1 from:** dans l'overlay, qui ne dépend pas du PC ni du transport USB CDC.

Chaque transaction série possède déjà un délai borné. La finalisation d'un upload est en plus annulée si une même phase microSD ne progresse pas pendant 120 secondes, et l'Assistant arrête le processus après 150 secondes sans aucune sortie. Une carte anormalement chaude ou plusieurs blocages consécutifs indiquent généralement un contrôleur microSD défaillant : sauvegardez son contenu, reformatez-la en FAT32 ou exFAT, puis remplacez-la si le défaut revient.

Le dossier du PC n'est pas un partage en temps réel : relancez `mdv-sync` après chaque modification. La commande avancée `sd-build-mdv` reste disponible pour reconstruire une image à partir des fichiers déjà présents dans `NanoQL/Drive1`.

Pour extraire les fichiers d'une image QLAY locale, sans carte ni port COM :

```text
python tools/nanoql_link.py mdv-extract MDV1.mdv MDV1_files
```

Pour télécharger puis extraire une image située dans `NanoQL/Drive1` :

```text
python tools/nanoql_link.py --port COMx mdv-extract MDV1.mdv MDV1_files --remote
```

Les octets des fichiers QDOS sont conservés tels quels. `nanoql_manifest.json` mémorise également leurs noms QDOS, leur type exécutable et leur taille de dataspace.

### Charger un programme SuperBASIC

Placez le QL à l'invite SuperBASIC, activez NanoQL Link avec S1, puis chargez n'importe quel fichier texte dont chaque ligne commence par un numéro :

```text
python tools/nanoql_link.py --port COMx basic chemin/vers/programme_bas
```

Le script saisit `NEW`, transmet les lignes au clavier distant afin que QDOS les tokenise fidèlement dans sa propre RAM, puis saisit `RUN`. Ajoutez `--no-run` pour charger sans démarrer. Cette méthode ne dépend pas de la structure mémoire privée d'une ROM QDOS et ne nécessite encore ni Microdrive ni QL-SD.

Le benchmark QL de Lawrence Woodman est inclus sous licence MIT et dispose d'une commande expérimentale :

```text
python tools/nanoql_link.py --port COMx benchmark
```

Ses sept tests durent chacun 20 secondes. La saisie de longs listings par clavier distant reste un outil de développement ; préférez QL-SD pour transférer et exécuter des programmes de façon fiable.

Pour reconfigurer temporairement la SRAM du FPGA sans remplacer le firmware BL616, indiquez le dossier extrait de la release ou un fichier Gowin `.fs`/`.bin` :

```text
python tools/nanoql_link.py --port COMx fpga chemin/vers/NanoQL-vX.Y.Z-Complete-3923
```

Le script choisit uniquement le fichier FPGA du dossier, décode directement le `.fs` si nécessaire et refuse les firmwares BL616 ou un binaire sans signature Gowin GW2AR-18. Le bitstream passe ensuite directement de l'USB au moteur JTAG du BL616, sans écriture sur la microSD. Après l'accusé de réception, le BL616 redémarre automatiquement en mode Companion et le port COM disparaît. Cette commande est destinée aux essais de développement ; après une coupure d'alimentation, le bitstream conservé dans la Flash FPGA redémarre.

Pour programmer la Flash de configuration de façon permanente avec le même firmware BL616 NanoQL :

```text
python tools/nanoql_link.py --port COMx fpga-flash chemin/vers/NanoQL-vX.Y.Z-Complete-3923 --yes
```

Cette commande identifie la Flash SPI, efface les blocs nécessaires, programme et vérifie le bitstream, puis recharge le FPGA. Ne coupez pas l'USB ou l'alimentation avant la fin. La commande facultative `fpga-flash-probe` vérifie l'identifiant JEDEC sans remplacer le bitstream. `fpga-flash-native` reste disponible comme solution de récupération avec le firmware Sipeed d'origine et un programmateur JTAG externe.

## English

NanoQL Link is the core's direct development interface. It can freeze the exact current fx68k state, write a program into the QL's 128 KiB RAM, and start it with developer-provided stack and program-counter values. This first mode is intentionally bare-metal and does not depend on SuperBASIC, microdrives, or private data structures from a particular QDOS release.

The transport path is PC USB CDC, BL616, internal SPI target 4, SDRAM arbiter, then fx68k. The unified BL616 firmware normally starts as a USB host for the keyboard. Pressing S1 after FPGA configuration, including while QDOS is already running, disconnects the USB-host keyboard and enumerates the `NanoQL Link` serial port. The FPGA, QDOS, SDRAM, microSD, and overlay are not reset. The Companion task continues serving the microSD and QL-SD images below NanoQL Link's priority. The remote keyboard can then take over.

S1 is also the Gowin FPGA MODE0 pin. Do not hold it while powering the board. Briefly press S1 only after the HDMI image appears or the NanoQL LEDs turn on. S2 is not used by NanoQL Link.

This CDC device is not the official FPGA Partner firmware's dual-channel `SIPEED USB Debugger`, so Gowin Programmer cannot use it directly. NanoQL Link instead provides its own direct commands for FPGA SRAM and configuration Flash. The official Sipeed profile is now only needed for recovery or external JTAG tools.

The PC utility is `tools/nanoql_link.py`. Unified firmware sources are in `firmware/bl616/nanoql_companion` and support board revisions 3921 and 3923.

The `tools/nanoql_setup.pyw` assistant exposes these operations in its **Binary injection** tab and stores paths and addresses in its per-user INI file. It can also restart QDOS without power cycling.

Flash the matching unified BL616 firmware once, boot NanoQL normally, connect the board to the computer with a USB data cable, wait for FPGA startup, and briefly press S1. Once the `NanoQL Link` serial port appears, run `python tools/nanoql_link.py --port PORT status`, followed by either `keyboard` or `demo`. Keyboard mode works on Windows, macOS, and Linux. Its default `auto` mode reads `Keyboard > QL ROM keyboard` directly from the FPGA overlay; this setting describes the ROM character table, not the physical PC keyboard, which the operating system handles. `--ql-layout fr` and `--ql-layout uk` are compatibility overrides only. Printable host characters are converted for the selected ROM and every key remains held in the QL matrix until release, allowing games and simultaneous inputs. On macOS, grant Input Monitoring and Accessibility permission to Terminal or Python when requested. The demo writes one central 32-line green band and then stops writing SDRAM. Use the `qdos` command to leave injected code and restart QDOS. A power cycle restores normal USB-host mode.

Run `python tools/nanoql_link.py --port COMx cpu-status` to display the selected CPU mode and measure its effective clock rate. The non-destructive `python tools/nanoql_link.py --port COMx link-stress` command checks USB stability for 30 seconds by default.

### Assembly development and debugging

The reproducible [`examples/asm-hello`](../examples/asm-hello/README.md) example assembles a program with `vasmm68k_mot`, injects it at `$30000`, and renders `HELLO NANOQL` directly into VRAM. It is a minimal starting point for integrating physical build-and-run testing into an SDK or editor.

NanoQL Link also provides composable diagnostics:

```text
python tools/nanoql_link.py --port PORT diagnose
python tools/nanoql_link.py --port PORT halt
python tools/nanoql_link.py --port PORT registers
python tools/nanoql_link.py --port PORT disassemble --count 12
python tools/nanoql_link.py --port PORT resume
python tools/nanoql_link.py --port PORT dump 0x20000 0x8000 screen.bin --halt --format binary
python tools/nanoql_link.py --port PORT dump 0x30000 0x100 code.txt --halt --format disassembly
python tools/nanoql_link.py --port PORT verify program.bin --address 0x30000 --halt
python tools/nanoql_link.py --port PORT poke 0x30000 4e 71 4e 71
python tools/nanoql_link.py --port PORT fill 0x24000 256 0xff
```

`peek` and `watch` read memory live without stopping the QL. `registers` halts fx68k between external bus cycles and directly exposes D0-D7, A0-A7, USP, SSP, the internal prefetch PC, current instruction, SR, and T/S/I/X/N/Z/V/C flags. It also prints raw bytes and MC68000 disassembly near the current instruction. `disassemble --count N` provides that code view alone. Capstone is installed automatically on first use. Debug reads cover the 64 KiB system ROM and base QL RAM. The CPU remains halted for subsequent `dump`, `poke`, or `fill`; add `--resume` to `registers` or `disassemble` to continue automatically when it was previously running. `dump --halt` and `verify --halt` briefly freeze the CPU for a coherent snapshot, then resume its exact previous state. `poke` and `fill` do the same around a verified write; add `--leave-halted` to inspect before resuming. `upload` loads and verifies a binary while leaving the CPU halted, and `run --pc ADDRESS --stack ADDRESS` starts it separately. `qdos` remains the recovery command that resets the QL.

The exposed PC is fx68k's hardware pipeline PC and may therefore be ahead of the opcode shown in `IR`, as expected from 68000 prefetch. NanoQL Link searches for the nearest matching `IR` word before that PC and marks it with `>`. Instructions after that address are exact; instructions shown before it are a heuristic reconstruction because MC68000 instructions have variable lengths and memory does not encode their reverse boundaries. Instruction stepping and hardware breakpoints are not implemented yet.

The serial port is selected once above the Assistant's **NanoQL Link** subtabs. Its **Debugger** subtab retains the latest register and flag capture in read-only but copyable fields. Synchronized panes separate raw addresses/opcodes from readable disassembly. A capture requests 20 instructions before and after PC by default; both counts and an optional direct code address are configurable.

The interface groups data registers, address registers, and processor state separately, with each group on one line and portable monospaced fields sized for their eight digits. The complete illustrated Tang Nano guide remains visible to the right of the connection controls, while the NanoQL Link subtabs use the full width below. The bottom log can be hidden or resized with its splitter; visibility and height are retained in the user settings. Code lists keep their own scrolling even when the complete window must scroll on a small display.

The memory section exports any valid system-ROM or QL-RAM range as binary, hexadecimal text, or disassembled text. Disassembly output contains readable instructions only, each prefixed by one tab, without addresses or raw opcodes, so it can be pasted directly into assembly source; use hexadecimal output when byte values are required. **Restart CPU at PC** cleanly resets the 68000 core with the selected PC and SSP; PC may target system ROM or base QL RAM. This is not hot editing: internal state, registers, and any partially executed instruction are reset. Arbitrarily changing D0-D7, A0-A7, SR, or PC while paused between external bus cycles would be unsafe because fx68k may be in the middle of an instruction, so those fields intentionally remain read-only.

An explicit capability signature identifies the active FPGA debugger: an old bitstream produces a clear request to program the new `.fs` instead of an opaque status code.

### PNG screenshots on the computer

While the remote keyboard is active, **F11** also saves a PNG screenshot, **F12** opens the overlay, and **F6** returns control to the computer. Holding F11 produces only one screenshot. Choose the screenshot folder before starting the remote keyboard; restart it after changing the folder. Some Macs and laptops require **Fn + F11** to send F11 instead of its system action.

From a terminal: `python tools/nanoql_link.py --port PORT keyboard --screenshot-folder captures`. Without that option, F11 uses `Pictures/NanoQL` under your home directory. This shortcut applies to the PC/Mac remote keyboard, not the USB keyboard connected to the Tang Nano's hub.

In **NanoQL Link > Remote control**, select the **Screenshot folder**, then **Capture screen (PNG)**. The folder is saved in the Assistant's INI settings. Each capture creates a timestamped `NanoQL-<date>-<time>-<identifier>.png` without overwriting earlier files. The remote keyboard can stay connected: its input is temporarily paused during the transfer and then resumed automatically.

Command line: `python tools/nanoql_link.py --port COMx screenshot captures` (on macOS/Linux, use the detected device path or omit `--port`). This requires the screenshot-capable FPGA bitstream, but no new BL616 firmware.

The FPGA copies the latest complete QL snapshot into a dedicated 32 KiB SDRAM buffer at physical address `$7D8000`, separate from both HDMI buffers and QL-visible RAM. The CPU is neither halted nor reset; video publication may be delayed during this one-time copy, then display updates continue throughout the USB transfer. Standard-library Python code converts the captured colors to PNG on the computer. The 1024 x 698 PNG matches HDMI **Sharp** geometry without smoothing or cropping, including the captured flash phase but no overlay or borders. This correction applies to QL modes 4 and 8 and requires no firmware reflash.

For raw 512 x 256 pixels intended for debugging rather than proportioned display, use `python tools/nanoql_link.py --port PORT screenshot captures --native`. By default the correction is baked into PNG dimensions, since some viewers ignore non-square-pixel metadata.

### Autonomous screenshots on microSD

Without a computer or NanoQL Link, open the overlay with **F12** and select **Screenshot to microSD**. The BL616 writes `NanoQL/Screenshots/NanoQL0001.png`, then increments the number without overwriting earlier captures. It uses the same corrected 1024 x 698 nearest-neighbour geometry as PC capture and excludes the overlay. Keep the board powered until `[OK] Saved ...` confirms that the file was closed correctly.

The overlay's first entry explicitly displays **Execution: Running** or **Paused**. **F9** changes that same state from either a physical USB keyboard or the remote keyboard. Pause suspends the 68000, IPC and QSound. HDMI stays active but silent. Press **F9** again to resume gameplay and sound. The overlay and microSD remain available. **F6** remains the remote-keyboard exit key, **F11** its PC screenshot shortcut, and **F12** opens the overlay.

### Using a folder as a Microdrive

The recommended path requires neither NanoQL Link nor a PC connection. Create one cartridge subfolder under `NanoQL/Microdrives` on the microSD, for example `NanoQL/Microdrives/Benchmark`, and place the QL files inside it. In the `F12` overlay, select **Build MDV1 from:** and then `Benchmark`. The BL616 creates `NanoQL/Generated/Benchmark.mdv`, mounts that QLAY image read/write as `mdv1_`, and resets only the QL.

The development `mdv-sync` command replaces `MDV1.mdv` and mounts it like a physical cartridge without resetting QDOS. In the graphical assistant it can run while the remote keyboard is active: the keyboard process releases all keys, performs the transfer through its own serial session, and resumes capture automatically. The keyboard no longer needs to be stopped and restarted, and two processes never compete for the NanoQL Link port. Use `DIR mdv1_` after synchronization.

To copy an existing image without mounting it, use **Upload MDV without mounting** in the same tab or `python tools/nanoql_link.py --port PORT mdv-put image.mdv`. The verified file is stored under `NanoQL/Drive1/Images`; QDOS is neither halted nor reset, and the image can be selected later from the overlay.

Subdirectories are flattened with `_`; for example, `tests/README.md` becomes `tests_README_md`. Resulting names must be ASCII and no longer than 36 characters. Conversion accepts up to 126 files and eight nested directory levels. A QLAY image is always 174,930 bytes, but only 253 512-byte sectors are allocatable to headers and data. The exact condition is `ceil((file_count + 1) × 64 / 512) + sum(ceil((file_size + 64) / 512)) <= 253`; a single file can therefore contain at most 128,960 bytes. At the QDOS prompt, enter `DIR mdv1_`, followed by a command such as `LRUN mdv1_program_bas`.

The ZX8302 hardware `WRITE` and `ERASE` commands are implemented. Sectors changed by QDOS are written back to the named image under `NanoQL/Generated`; `SAVE`, reload, and persistence across QL reset are physically validated. The source folder is not a live share and is not modified. Do not run **Build MDV1 from:** again after an important save, because rebuilding replaces the image and its changes. `SAVE mdv1_TEST_mdv` adds a QDOS file named `TEST_mdv` inside the cartridge; the suffix is part of the QDOS name and does not create another `TEST.mdv` cartridge image.

To test writes from SuperBASIC, first mount a cartridge created with **Build MDV1 from:**, then enter:

```text
100 PRINT "NANOQL MICRODRIVE WRITE OK"
110 PRINT 2+2
SAVE mdv1_write_test_bas
DIR mdv1_
NEW
LRUN mdv1_write_test_bas
```

The program must print the message followed by `4`. After a QL reset, `DIR mdv1_` and `LRUN mdv1_write_test_bas` must still work. After a complete power cycle, manually select `NanoQL/Generated/Benchmark.mdv` under **Microdrive 1:** before repeating the read test, because the generated image is not automatically remounted during startup.

### Managing microSD files in development mode

The user folder is `NanoQL/Drive1` on the microSD. The preparation tool creates it automatically, and users can populate it directly from Windows, Linux, or macOS. NanoQL Link provides access without removing the card:

```text
python tools/nanoql_link.py --port COMx sd-list
python tools/nanoql_link.py --port COMx sd-put program_bin
python tools/nanoql_link.py --port COMx sd-get program_bin
python tools/nanoql_link.py --port COMx sd-mkdir demos
python tools/nanoql_link.py --port COMx sd-delete old_bin --yes
```

`sd-put program_bin demos/program_bin` uses a path relative to `NanoQL/Drive1`. To keep the source filename and upload elsewhere, use `sd-put program_bin --card-folder /` or `--card-folder /Games/Demos`. In the Assistant, open **NanoQL Link > Microdrive and microSD files**, enter the folder and choose a file. Missing folders are created and an existing file of the same name is replaced after size and CRC32 verification. This feature requires updated BL616 firmware. Unmount disk images before replacing them.

To synchronize a PC folder directly without removing the card, use the developer command:

```text
python tools/nanoql_link.py --port COMx mdv-sync path/to/folder --name NANOQL
```

This experimental developer command recursively converts the folder to a QLAY cartridge, unmounts the previous image, uploads `MDV1.mdv`, mounts it for the current session, and resets only the QL. It no longer holds the QL in reset during transfer, so a USB interruption cannot leave the board blocked. For normal use, prefer **Build MDV1 from:** in the overlay; it does not depend on a PC or USB CDC.

Every serial transaction is already bounded. Upload finalization is additionally cancelled when one microSD phase makes no progress for 120 seconds, and the Assistant stops its child process after 150 seconds without output. An unusually hot card or repeated stalls usually indicates a failing microSD controller: back up its contents, reformat it as FAT32 or exFAT, and replace it if the fault returns.

This is a synchronization operation rather than a live PC share, so rerun `mdv-sync` after changing the source folder. The advanced `sd-build-mdv` command remains available to rebuild an image from files already stored under `NanoQL/Drive1`.

Extract files from a local QLAY image without a board or serial port:

```text
python tools/nanoql_link.py mdv-extract MDV1.mdv MDV1_files
```

Download and extract an image stored under `NanoQL/Drive1`:

```text
python tools/nanoql_link.py --port COMx mdv-extract MDV1.mdv MDV1_files --remote
```

QDOS file bytes are preserved exactly. `nanoql_manifest.json` also records their QDOS names, executable types, and dataspace sizes.

To load a numbered SuperBASIC text file, leave the QL at its SuperBASIC prompt and run `python tools/nanoql_link.py --port COMx basic path/to/program_bas`. NanoQL Link enters `NEW`, sends every source line through the remote keyboard so QDOS performs its own ROM-compatible tokenization, and then enters `RUN`. Add `--no-run` to load only. The included MIT-licensed benchmark has the experimental shortcut `python tools/nanoql_link.py --port COMx benchmark`. Remote typing is a development convenience; prefer QL-SD for reliable program transfer and execution.

The command `python tools/nanoql_link.py --port PORT fpga path/to/NanoQL-vX.Y.Z-Complete-3923` selects the FPGA file from an extracted release folder and streams it directly into FPGA SRAM through the BL616 JTAG engine. A Gowin `.fs` or `.bin` file may also be supplied directly. The script decodes `.fs` data and rejects BL616 firmware or a binary without the GW2AR-18 Gowin signature before programming. After acknowledging completion, BL616 automatically restarts in Companion mode and the serial port disappears. It is temporary development programming; the FPGA Flash bitstream returns after power cycling.

To program FPGA configuration Flash permanently with the same NanoQL BL616 firmware:

```text
python tools/nanoql_link.py --port PORT fpga-flash path/to/NanoQL-vX.Y.Z-Complete-3923 --yes
```

This command identifies SPI Flash, erases the required blocks, programs and verifies the bitstream, then reloads the FPGA. Do not disconnect USB or power before completion. The optional `fpga-flash-probe` command checks the JEDEC identifier without replacing the bitstream. `fpga-flash-native` remains available as a recovery route with Sipeed original firmware and an external JTAG programmer.
