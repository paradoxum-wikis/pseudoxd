# pseudoxd

**pseudoxd** is the next iteration of Pseudo3D, it allows one to generate spritesheets for the wikis' infoboxes, and also generate one off images for any Roblox model.

## Installation

The plugin can be obtained via the Roblox [Creator Store](https://create.roblox.com/store/asset/87730204526452/pseudoxd), or done so manually.

To install it manually, head to the [releases](https://github.com/paradoxum-wikis/pseudoxd/releases) page to download the latest version, then drag the downloaded `rbxm` into your Roblox Studio plugins folder:

- Windows: Windows + R > `%localappdata%\Roblox\Plugins` > Enter
- macOS: Finder > Command + Shift + G > `~/Library/Roblox/Plugins` > Enter
- Linux (Vinegar):
    - Flatpak: `cd ~/.var/app/org.vinegarhq.Vinegar/data/vinegar/appdata/Roblox/Plugins`
    - Native: `cd ~/.local/share/vinegar/appdata/Roblox/Plugins`

## Usage

After installation, the plugin will be available in Roblox Studio's plugin menu. To use it, simply open the pseudoxd plugin from said menu.

To attach an animation to a model, put an `KeyframeSequence` inside of it. Multiple `KeyframeSequence` can be attached to a model, and can be hotswapped during session. Additionally, models can be nested inside of each other with its own `KeyframeSequence`, allowing multiple models and animations to be played simultaneously.

To export a sprite, go to `pseudoxd_output` inside `StarterGui`. You can either export either the whole folder or the individual files found inside of it. You may do this by right-clicking and selecting "Export as Obj", the sprites will be exported to the same location as the "model".

## FAQ

**What's the difference between Depth and Zoom?**

- Depth pushes your pivot point inwards/outwards, changing the point which the camera rotates around.

**How do I cycle between multiple animations for a model?**

- A model can have multiple `KeyframeSequence` attached to it, you can then cycle through them with the Clip keys.

**How do I capture a model that has 2 separate models in 1, with their own animations?**

- Models can be nested inside of each other with their own `KeyframeSequence` and the session will discover them automatically.

## License

[MIT](./LICENSE)
