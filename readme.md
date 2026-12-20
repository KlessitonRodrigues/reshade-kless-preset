## ReShade Preset: Reshade Kless Preset

This preset improves color, shadows, texture detail, and sharpness in supported games.

## Installation

### 1) Copy the preset files to the game folder

1. Download this repository as ZIP from GitHub (**Code** > **Download ZIP**) and extract it.
2. Copy **all files and folders** from the `game_folder` directory into the same folder as the game executable:
   - `dxgi.dll`
   - `ReShade.ini`
   - `ReShadePreset.ini`
   - `reshade-shaders/` (Shaders, Textures and Addons)

No ReShade installer is required; the bundled `dxgi.dll` already includes ReShade.
For games using a different rendering API (e.g. Vulkan or OpenGL), install ReShade from https://reshade.me/ and copy only `ReShadePreset.ini`, `ReShade.ini` and `reshade-shaders/` instead.

### 2) Launch the game

1. Start the game. ReShade should load automatically.
2. Open the ReShade menu (default key is usually `Home`) to adjust effects or load `ReShadePreset.ini`.

## Shaders & Addons

| Shader                              | Description                                                                            |
| ----------------------------------- | -------------------------------------------------------------------------------------- |
| **Ambience** (`ambient_v3.fx`)      | Better shadows and vegetation color via ambient removal, contrast curves, color boost and color limit. |
| **Levels** (`light.fx`)             | Black/white point remap for contrast balance, plus light intensity/spread control.     |
| **Unit Sharpen** (`qUINT_sharp.fx`) | Better image clarity and texture details via depth-enhanced local contrast sharpening. |

## Performance HUD Addon

| Parameter                    | Config key         | Description                                                  |
| ---------------------------- | ------------------ | ------------------------------------------------------------ |
| Show performance issues only | `ColorLinesByLoad` | Colors lines by load and auto-shows lines in a warning state |
| Show CPU usage               | `ShowCPU`          | CPU usage                                                    |
| Show core usage              | `ShowCore`         | Per-core CPU usage                                           |
| Show GPU usage               | `ShowGPU`          | GPU usage per adapter                                        |
| Show GPU temperature         | `ShowGPUTemp`      | GPU temperature                                              |
| Show power draw              | `ShowPower`        | GPU power draw                                               |
| Show VRAM usage              | `ShowVram`         | VRAM used in GB                                              |
| Show RAM usage               | `ShowRam`          | System RAM used in GB                                        |
| Show battery level           | `ShowBattery`      | Battery charge percentage on laptops                         |
