# Layer Frame Converter for Aseprite

<img src="./image/screen.png" alt="">


English | [日本語](README_ja.md)

An Aseprite script that converts layers to frames, and frames to layers.

- **Layer > Frame**: Spreads the selected layers of the current frame across the frames of a new layer, one layer per frame
- **Frame > Layer**: Spreads the selected frames of the active layer across new layers, one frame per layer

The original layers and cels are never changed. A conversion can be undone in a single step.

## Requirements

- Tested with Aseprite v1.3.18.6

## Installation

1. Download `layer-frame-converter.lua` from this repository
2. In Aseprite, choose `File > Scripts > Open Scripts Folder`
3. Put `layer-frame-converter.lua` into that folder
4. In Aseprite, choose `File > Scripts > Rescan Scripts Folder`
5. `layer-frame-converter` now appears under `File > Scripts`

If you use it often, assign a shortcut in `Edit > Keyboard Shortcuts`.

## Usage

### Layer > Frame

1. Show the frame you want to convert
2. Select the layers in the timeline (Shift+click to select several)
3. Choose `File > Scripts > layer-frame-converter`
4. Set `Mode` to `Layer > Frame` and press OK

Example: layers 1, 2 and 3 are selected and frame 2 is shown (default settings)

| Frame | Content of the new layer |
|---|---|
| 2 | Layer 1 |
| 3 | Layer 2 |
| 4 | Layer 3 |

- If there are not enough frames, new frames are added after the last frame
- The new layer is placed above the topmost selected layer
- A selected group is flattened into one image, as it looks on the canvas (RGB sprites only)

### Frame > Layer

1. Select the layer, then select the frames in the timeline (click the frame numbers; Shift+click to select several)
2. Show the frame where the new cels should go
3. Choose `File > Scripts > layer-frame-converter`
4. Set `Mode` to `Frame > Layer` and press OK

- The new layers are placed above the active layer and named `<Layer Name>_<source frame number>` (e.g. `convert_3`)
- All new cels are placed in the frame that is shown

## Dialog

| Option | Description |
|---|---|
| `Mode` | Direction of the conversion: `Layer > Frame` / `Frame > Layer` |
| `Sort` | Order. In Layer > Frame: `Bottom > Top` (the bottom layer goes to the first frame) / `Top > Bottom`. In Frame > Layer: `Start > Last` (the first frame becomes the bottom layer) / `Last > Start` |
| `Hidden` | Layer > Frame only. How hidden layers are handled. `Empty`: leave an empty frame / `Skip`: skip the layer / `Show`: copy it as if it were visible |
| `Start From` | Layer > Frame only. The first frame to fill. `Current Frame`: the frame that is shown / `1st Frame`: frame 1 |
| `Empty` | Frame > Layer only. How empty frames are handled. `Empty`: create an empty layer / `Skip`: skip the frame |
| `Layer Group` | Frame > Layer only. Puts the new layers in a group named `Layer Name` |
| `Layer Name` | Name of the new layer. Default: `convert` |

- Options that the current mode does not use are disabled
- The dialog remembers the values you chose last time

## What is copied

- The cel image, its position and the cel opacity
- The opacity and blend mode of the source layer are not applied. New layers use the Normal blend mode
- Tilemap layers are copied as images made of their tiles (tile flips are not supported)
- Reference layers are ignored
