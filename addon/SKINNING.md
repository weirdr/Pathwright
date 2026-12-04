# Skinning the Pathwright addon

The addon draws its frames in one place, `Pathwright_Guide/Skin.lua`, in the colors of the theme
chosen in its settings (`/pw`, Appearance). It no longer takes the style of a UI suite (ElvUI,
EllesmereUI, SpartanUI) by itself: a skin registered as below does that.

## Your own skin

```lua
if PathwrightAPI then
    PathwrightAPI.RegisterSkin("MySkin", function(frame, kind)
        -- kind: "window", "panel", "button" or "icon"
    end)
end
```

The function runs on every frame already made and on every frame made later. Frames:

| Frame | Kind | Fields |
|---|---|---|
| `PathwrightTodo` (full guide) | window | `accent` (top line), `zone`, `level`, `rows`, `nextRows` |
| `PathwrightMini` (minimal guide) | window | `accent`, `name`, `sub`, `dist` |
| `PathwrightMiniNext` (minimal guide's next steps) | panel | `title`, `rows` |
| the minimal guide's labels, the item and talent names near the action bars | panel | `text` or `name` |
| `PathwrightTracker` (quest panel) | panel | `line` (under the tabs) |
| `PWItemButton`, `PathwrightItemButton<n>` | icon | `icon`, `cooldown` |

The compass bar (`PathwrightCompass`), the arrow (`PathwrightArrow`), the mark above an NPC's
head (`PathwrightNpcMark`) are not boxes and are not skinned. The addon's settings are in its
own window (`PathwrightSettings`, a window; the cog's quick menu is `PathwrightQuickSettings`, a panel).

`PathwrightAPI.GetFrames()` returns `{ { frame = ..., kind = ... }, ... }` for the frames made so
far. `PathwrightAPI.version` is 2 since the frames above (1: `PathwrightNext`, `PathwrightTalents`).
