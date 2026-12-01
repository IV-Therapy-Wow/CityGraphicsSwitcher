Bundled shared libraries

These standard library sources are version-matched to the libraries embedded in Leatrix Maps and Leatrix Plus 1.60.38:

- LibStub-1.0 — minor 2
- CallbackHandler-1.0 — minor 8
- LibDataBroker-1.1 — minor 4
- LibDBIcon-1.0 — minor 56

They are bundled so ForeverAddonManagerPlus can use standard minimap-button registration without requiring another addon. LibStub shares the registered library instances with other addons that bundle or provide the same libraries; a later/higher library version can upgrade the shared instance normally.

The addon uses LibDataBroker/LibDBIcon for button creation, saved position, dragging, minimap-shape positioning, and compatibility with minimap button managers such as Leatrix Plus. The addon-specific synchronization border and effects are layered onto the LibDBIcon button.
