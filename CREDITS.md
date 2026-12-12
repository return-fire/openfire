# Credits

## Return Fire

Open Fire is a remake of Return Fire by Silent Software. The original's maps, sounds, music, films and vehicle icons
come from the player's own copy at runtime; none of them are in this repository. The in-game Credits screen thanks the
original team first.

## Engine

[Godot Engine](https://godotengine.org), under the MIT licence (<https://godotengine.org/license>). The in-game
Credits screen shows its licence text.

## Online

Online play by code goes through [godot-rendezvous](https://github.com/PetterRuud/godot-rendezvous) (`addons/rendezvous`,
MIT, copyright 2026 PetterRuud) and Godot's [webrtc-native](https://github.com/godotengine/webrtc-native) extension
1.2.2 (MIT, copyright 2018 Godot Engine), which ships as a library beside the program and contains:

| Component                                                          | Licence                              |
| ------------------------------------------------------------------ | ------------------------------------ |
| [libdatachannel](https://github.com/paullouisageneau/libdatachannel) | Mozilla Public License 2.0           |
| [libjuice](https://github.com/paullouisageneau/libjuice)           | Mozilla Public License 2.0           |
| [usrsctp](https://github.com/sctplab/usrsctp)                      | BSD 3-Clause                         |
| [libsrtp](https://github.com/cisco/libsrtp)                        | BSD 3-Clause (Cisco Systems)         |
| [Mbed TLS](https://github.com/Mbed-TLS/mbedtls)                    | Apache 2.0 (or GPL 2.0 or later)     |
| [plog](https://github.com/SergiusTheBest/plog)                     | MIT                                  |

Their licence texts are in the `licenses/` folder of every download. Their source, unchanged, is at the links above.

## Fonts

Both under the SIL Open Font License, version 1.1; the licence texts sit next to the fonts.

| Font         | File                          | Copyright                                                                       | Licence                     |
| ------------ | ----------------------------- | ------------------------------------------------------------------------------- | --------------------------- |
| Oswald       | `assets/fonts/Oswald.ttf`     | 2016 The Oswald Project Authors (<https://github.com/googlefonts/OswaldFont>)   | `assets/fonts/OFL.txt`      |
| Exo 2 Italic | `assets/fonts/Exo2-Italic.ttf`| 2013 The Exo 2 Project Authors (<https://github.com/googlefonts/Exo-2.0>)       | `assets/fonts/Exo2-OFL.txt` |

## Launcher picture

`assets/launcher/boxart.jpg` was made for this project with an AI image generator. It is not the original's box art.

## Everything else

The vehicle and building models (built in code, `scripts/models.gd`), terrain, menus, badges, logo, icons, shaders,
tools, tests and the screenshots in `docs/images/` (taken on generated maps) are this project's own, under the GNU
General Public License, version 3 (`LICENSE`).
