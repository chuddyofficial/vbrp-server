# Apex Notify - FiveM Notification System

## Description
**Apex Notify** is an advanced notification system for FiveM servers, built with a focus on performance, customization, and modern UI design.

The script provides a fully customizable notification experience with support for animations, sounds, custom notification types, administrative broadcasts, and a built-in visual editor directly inside the game.

The system uses a modern NUI interface powered by JavaScript, allowing real-time configuration changes without restarting the resource.

---

# Features

## Advanced Notification System
- Modern animated notifications
- Dynamic progress bar
- Custom sounds per notification type
- Notification stack limiter
- Multiple screen positions
- Drag & drop custom positioning

## Notification Types
- Info
- Success
- Warning
- Error
- Fully custom notification types

## Visual Customization
- Fully customizable:
  - Primary colors
  - Background colors
  - Borders
  - Border radius
  - Width
  - Progress bar
  - Shadows
  - Templates

## Built-In Visual Editor
- Real-time preview
- Instant style updates
- Full administrative panel
- No resource restart required

## Broadcast System
- Global broadcasts
- Job-based broadcasts
- Administrative announcements
- Preview before sending

## Audio System
- Individual sounds per notification type
- Volume control
- Optimized sound cache system

## Template System
- Multiple visual templates
- Configurable layouts
- Icon size settings
- Top or side progress bars

## Optimized Performance
- Audio caching
- Synced configuration system
- Optimized rendering
- Maximum notification stack control

---

# Usage

## Basic Notification

```lua
exports['apex_notify']:NotifyClient(
    source,
    "Example notification message",
    "info",
    "Information",
    5000
)