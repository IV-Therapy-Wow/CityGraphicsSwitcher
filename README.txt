# City Graphics Switcher 1.1.2 — LibDBIcon minimap integration

Author: IV Therapy — Waffle House  
Client: WoW Forever 1.60.1 (Interface 16001)

This build is based on the revised 1.1.2 two-tab addon. It retains separate In-City and Outside-City profile values, independent Apply and Save actions, the city-tab-only Use Outside-City Settings button, named profile overwrite confirmation, and the custom circular city minimap icon, now registered through LibDataBroker and LibDBIcon. The default square LibDBIcon background and tracking-border layers are hidden; the icon artwork supplies its own circular edge.

## Installation

1. Close World of Warcraft.
2. Back up `WTF\Account\<account>\SavedVariables\CityGraphicsSwitcher.lua` if desired.
3. Extract the `CityGraphicsSwitcher` folder into `Interface\AddOns`.
4. Ensure the folder contains `CityGraphicsSwitcher.toc`, `CityGraphicsSwitcher.lua`, the `Libs` folder with the four bundled LibStub/CallbackHandler/LibDataBroker/LibDBIcon files, and both files in `Textures`.
5. Start WoW and enable City Graphics Switcher.

Existing 1.1.2 profiles remain in the same SavedVariables schema. This build does not include the later 1.1.3 hardware-recommendation capture feature.

## UI background artwork

The settings viewport now uses the selected dark-fantasy artwork, with a deep-indigo translucent overlay to preserve contrast behind setting labels, sliders, values, and buttons. The artwork is cropped proportionally to fit the settings viewport rather than stretched. Blizzard GameTooltip remains separate from the background and retains its normal readable tooltip styling.

The artwork is bundled as `Textures\CityGraphicsSwitcher_Background.tga`; no external image file or additional addon dependency is required.

## Additional graphics and weather controls

Revision 4 adds these CVar-backed controls to both the In-City and Outside-City tabs. Each value is stored independently in each profile tab and participates in the existing Apply, Save, Load, Capture and automatic-switching workflows.

| Setting | CVar | Slider range |
|---|---|---:|
| Sun Shafts | `sunShafts` | 0–2 |
| Fullscreen Glow | `ffxGlow` | 0–1 |
| Footprint Particles | `showfootprintparticles` | 0–1 |
| Volume Fog | `volumeFog` | 0–1 |
| Volume Fog Level | `volumeFogLevel` | 0–3 |
| Sky Cloud Detail | `SkyCloudLOD` | 0–3 |
| Weather Intensity | `weatherDensity` | 0–3 |

The ranges above were checked against the WoW Forever 1.60.1 client. Sun Shafts requires a full client restart before the visual change takes effect. Blizzard's CVar metadata provides short descriptions for some of these settings, but does not provide explanations for every numeric level; the addon does not invent missing per-level descriptions. Weather Density has no description in the Blizzard CVar metadata, so its tooltip shows the CVar and range without adding an unofficial description.

## Slider step buttons

Every slider now has a **-** button on its left and a **+** button on its right. Each click changes the active tab's unsaved editor draft by exactly one configured slider step. The buttons stop at the slider minimum and maximum. They do not independently apply or save settings; use the existing Apply and Save to Profile actions.

## In-app console log

All City Graphics Switcher status, diagnostic, warning and action messages are collected in the addon window rather than printed into the chat frame.

- **Show Logs** opens the console panel.
- **hide logs** hides it again.
- The log is hidden by default.
- The log appears immediately above the bottom action buttons.
- The log has a black background, white text, and a vertical scrollbar. Mouse-wheel scrolling is supported when available.
- The log keeps the most recent 250 messages. Messages generated before the panel is opened are retained and shown when the log is displayed.

## Editor tabs and actions

The panel has two horizontal tabs: **In-City Graphics** and **Outside-City Graphics**. Both show the same graphics sliders but read/write different values in the active profile.

Each tab has separate actions:

- **Apply In-City / Apply Outside-City** changes the live client CVars using values currently shown on that tab. It does not save those values to the profile.
- **Save to Profile** writes the current tab's slider values to the active profile. It does not change live client CVars.
- **Use Outside-City Settings** appears only on the In-City tab. It copies the active profile's saved Outside-City values into the In-City sliders. It changes only the unsaved In-City editor draft; it does not apply or save them.

Apply and Save are independent. You can Apply without saving, or Save without applying.

## Named profiles

- Enter a name in the profile name field and click **Save Profile** to create a profile containing both current editor tabs.
- If the name already exists, an explicit **ARE YOU SURE YOU WANT TO OVERWRITE** confirmation appears. **Yes, Overwrite** replaces both tabs with the current editor values. **No, Cancel** leaves the existing profile unchanged.
- Saving a named profile does not apply either tab to the live client.
- Select a profile in the dropdown and click **Load Profile** to make it active and load both tabs into the editor. Loading does not apply graphics.
- **Delete** removes a selected inactive profile. The active profile cannot be deleted.

## Outside-City settings are independent

Changing graphics in Blizzard's standard Graphics menu does **not** automatically update a profile's saved Outside-City settings. The addon reads live values for its normal operation but does not silently write those changes into saved profiles.

To explicitly capture current live graphics into the active profile's Outside-City settings, use `/cgs capture` and confirm the popup. This remains an explicit opt-in operation; no automatic capture occurs.

## Automatic switching

The addon checks the current zone every second and reacts to zone/world events. When entering a listed major city, it applies the active profile's `city` settings. When leaving, it applies the active profile's `outside` settings.

Switching is suspended while the player is in a raid. It resumes after leaving the raid and reevaluates the current location.

Supported cities in this build:

- Stormwind City
- Orgrimmar
- Ironforge
- Darnassus
- Undercity
- Thunder Bluff
- Silvermoon City
- The Exodar
- Shattrath City
- Dalaran
- Valdrakken
- Dornogal

## Minimap button

This is a maintenance update within version 1.1.2; the addon version has not changed.


The minimap button registers as a standard LibDataBroker data object and LibDBIcon button, making it discoverable by Leatrix Plus's **Minimap Button Bag** and **Kept buttons** editor under the readable name **City Graphics Switcher**. Use `/cgs status` to verify registration and check the Leatrix Plus bag/exclusion settings in-game.

LibDBIcon owns dragging, saved position, and shape-aware positioning. This uses the same shared library implementation that Leatrix Maps and Leatrix Plus use, rather than a separate positioning algorithm inside City Graphics Switcher. The custom city icon and tracking ring are retained. The addon bundles the required libraries, so Leatrix Maps and Leatrix Plus are not dependencies.

- Left-click: open/close the configuration panel.
- Drag: reposition using LibDBIcon; the position remains saved.
- `/cgs minimap`: toggle visibility.
- `/cgs minimap show`: show button.
- `/cgs minimap hide`: hide button.
- `/cgs minimap shape`: report the current shape and dimensions.

Existing 1.1.2 `angle` and `hidden` settings are retained and migrated to LibDBIcon's standard `minimapPos` and `hide` fields without resetting profiles. Minimap-position polling has been removed; size and display-scale changes trigger an event-driven refresh.

## Slash commands

| Command | Description |
|---|---|
| `/cgs` | Open/close the configuration panel. |
| `/citygfx` | Alias for `/cgs`. |
| `/cgs status` | Show current mode, active profile, raid status, and selected editor tab in the in-app log. |
| `/cgs check` | Immediately reevaluate location. |
| `/cgs normal` | Manually restore active profile Outside-City settings; unavailable in raids and while in a listed city. |
| `/cgs ranges` | Show live CVar values, defaults, slider ranges, and restrictions in the in-app log. |
| `/cgs diagnose` | Alias for `/cgs ranges`. |
| `/cgs refresh` | Refresh live CVar readings and reload the active profile's editor values. |
| `/cgs capture` | Open the explicit current-live-values-to-Outside-City capture confirmation. |
| `/cgs minimap` | Toggle minimap button visibility. |
| `/cgs minimap show` | Show minimap button. |
| `/cgs minimap hide` | Hide minimap button. |
| `/cgs minimap shape` | Report detected minimap shape and dimensions in the in-app log. |
| `/cgs help` | Write command summary to the in-app log. |

## Important behaviour summary

- Apply changes live graphics only; it does not save.
- Save to Profile persists only the selected tab; it does not apply.
- Use Outside-City Settings copies saved outside values into the In-City draft only.
- Save Profile creates a named profile or asks explicitly before overwriting an existing one; it does not apply.
- Load Profile changes the active profile and editor values only; it does not apply.
- Blizzard Graphics menu changes never automatically overwrite saved Outside-City values.
- Addon messages appear in the optional in-app console log, not as chat-frame output.

## Compatibility and maintenance notes

- Preserves the 1.1.2 SavedVariables schema (schema version 2) and existing profile data.
- Does not include the rejected 1.1.3 hardware-recommendation capture feature.
- `/cgs refresh` now refreshes the live CVar diagnostics without overwriting unsaved editor drafts.
- Added the selected dark-fantasy artwork as the settings viewport background, with a dark-indigo readability overlay.

- Replaced the independent minimap button and shape/drag code with standard LibDataBroker and LibDBIcon registration.
- The button now appears in Leatrix Plus Minimap Button Bag and Kept buttons configuration.
- Preserved the existing custom city icon, tracking ring, tooltip, click action, and drag-followed-by-click protection.
- Retained the existing SavedVariables schema and migrated the minimap angle/visibility values to LibDBIcon's standard keys. Existing graphics profiles are unchanged.
- Removed the one-second minimap-position ticker; minimap-size and display-scale changes refresh the position through events/hooks.
- Bundled LibStub, CallbackHandler, LibDataBroker, and LibDBIcon. Neither Leatrix addon is required.


- Uses the standard LibDBIcon `Refresh` API for position refreshes rather than the optional `SetButtonToPosition` extension.
- Sets button size and icon texture directly on the registered LibDBIcon frame.
- Hides the default square background and tracking-border textures; the supplied city artwork already contains its own circular border and transparent corners.
- `/cgs status` reports the LibDBIcon registry state, visible label, `db.hide` and visibility states, parent frame, Leatrix Plus Button Bag toggle, and matching Kept Buttons entry for troubleshooting.
