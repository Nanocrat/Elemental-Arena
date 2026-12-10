# 2D Effects Tools (research, 2026-12-10)

The owner asked which free art tools Claude could drive (through MCP) to paint 2D effects (flipbooks, slashes, flares) instead of only building them from code. None are installed yet; this is the shortlist. All are community projects: check the README and version support before installing.

## Recommendation
1. **Krita + a Krita MCP server** (free, best fit for painted VFX). Claude creates canvases and layers, paints with Krita's brushes, and exports PNG frames, then looks at its own exports to adjust. Good for flipbook frames of fire, smoke, ink splashes and slash arcs in our toon style.
   - krita-mcp (MaryFellowes): a Krita plugin with a local server on port 5678 plus an MCP server; one `claude mcp add` line. [PyPI](https://pypi.org/project/iflow-mcp_maryfellowes-krita-mcp/)
   - A Krita 6 MCP server (MIT) that paints with native brushes and returns inline PNG previews. [Glama: Krita servers](https://glama.ai/mcp/servers/integrations/krita)
   - For AI-assisted painting inside Krita: [Krita AI Diffusion](https://raw.githubusercontent.com/Acly/krita-ai-diffusion/main/README.md) (local, needs a GPU).
2. **Aseprite + an Aseprite MCP server** (Aseprite is paid, about $20, or free if you build it from source). Best for frame-by-frame sprite sheets: Claude draws each frame, animates and exports a sheet. Needs Aseprite 1.3+.
   - [diivi/aseprite-mcp](https://github.com/diivi/aseprite-mcp) (Python, large toolset, preview exports)
   - [rheux/aseprite-mcp](https://lobehub.com/mcp/rheux-aseprite-mcp) (Node, `claude mcp add` with `ASEPRITE_PATH`)
   - aseprite-live-mcp (a Lua bridge inside Aseprite, so you watch it draw live)
3. **ComfyUI + a ComfyUI MCP server** (free, local generation, needs a decent GPU): generate effect frames from prompts and workflows, then clean them up in Krita or GIMP. [alecc08/comfyui-mcp](https://github.com/alecc08/comfyui-mcp), [artokun/comfyui-mcp](https://raw.githubusercontent.com/artokun/comfyui-mcp/main/README.md)
4. Clean-up and editing: GIMP 3 MCP servers ([LobeHub](https://lobehub.com/en/mcp/gimp-mcp-gimp-mcp-server)) or Photopea in the browser (`claude mcp add -s user photopea -- npx -y photopea-mcp-server`, [README](https://raw.githubusercontent.com/attalla1/photopea-mcp-server/main/README.md)).

Already connected in this environment: **Blender MCP** (3D) and a **Figma MCP** (UI design; Figma's generation tools can also make images).

## How it would plug into the game
Effects painted as flipbook sheets go into `assets/vfx/<effect>.png` and are played with a `CPUParticles3D`/`GPUParticles3D` using a `ParticleProcessMaterial` with `particles_anim_h_frames`/`v_frames` (or a billboard `Sprite3D` with `hframes`). They should follow [[Art Direction]] (toon, flat colour, ink outlines) and go through owner previews first (Owner Preferences).
