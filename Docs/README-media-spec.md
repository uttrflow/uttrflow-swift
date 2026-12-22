# README Media Specification
## UTT-1035: Demo GIF and Social Preview

**Status:** In Progress  
**Owner:** designer  
**Priority:** High  
**Parent:** UTT-1029 (100 stars + 100 contributors in 7 days)

---

## Executive Summary

This document specifies the visual assets needed for the README hero section. The current static banner image is replaced with a dynamic demo GIF that showcases the core value proposition: fast, accurate dictation and smart clipboard access.

---

## Part 1: Demo GIF (README Hero)

### Purpose
Replace `Docs/media/readme-banner.png` with a 10-15 second animated GIF that demonstrates the two primary features in a single, cohesive flow.

### Dimensions
- **Size:** 1280x720 pixels (16:9 aspect ratio)
- **Format:** GIF, optimized with transparency, ~2-3MB max
- **Frame rate:** 15-20 fps

### Content Flow (10-15 seconds total)

#### Scene 1: Dictation (6-8 seconds)
**0:00-0:03** - Setup
- Clean desktop with a code editor (VS Code or Xcode) open
- Cursor at end of a function definition
- Uttrflow dock icon visible (bottom-right corner)

**0:03-0:06** - Invoke dictation
- Visual indicator: ⌃⌥ keys highlighted on screen
- User mimes pressing Control+Option
- Floating microphone level meter appears at screen edge (shows audio input)

**0:06-0:10** - Speak and land
- User "speaks" (visual cue: mouth animation or waveform)
- Text appears word-by-word at cursor:
  ```swift
  func fetchUser(id: Int) -> User {
      // fetch the user from the database
  }
  ```
- Fillers (um, uh, the) visually struck through as they're spoken
- Final punctuation added automatically

**0:10-0:13** - Release and return
- Microphone meter fades
- Dock icon shows active state briefly
- App regains focus

#### Scene 2: Smart Clipboard (4-6 seconds)

**0:03-0:06** - Invoke clipboard
- User mimes ⇧⌘V (Shift+Cmd+V)
- Clipboard panel slides in from right edge (macOS HIG compliant)

**0:06-0:10** - Browse and paste
- Show 3-4 diverse clipboard items:
  1. SQL query (with language chip badge)
  2. API key (masked: `sk-••••••••••••••••••`)
  3. File path (with icon)
  4. Code snippet (with reformat button)
- User highlights the SQL query
- Cursor jumps to target location
- Content pastes cleanly

### Visual Style

#### Color Palette (from existing design system)
```
Primary: #0b7f76 (Uttrflow green)
Background: #f5f5f7 (macOS light gray)
Surface: #ffffff (white)
Text Primary: #1d1d1f (dark gray)
Text Secondary: #86868b (medium gray)
Accent: #0071e3 (system blue for interactive elements)
Error: #ff3b30 (red for errors)
Success: #34c759 (green for success states)
```

#### Typography
- **Font:** San Francisco (system font)
- **Headings:** 24-32pt, bold
- **Body:** 14-16pt, regular
- **Code:** SF Mono or monospace fallback

#### Animation Principles
- **Easing:** Ease-out for entrances, ease-in for exits
- **Duration:** 400-600ms for primary actions
- **Micro-interactions:** 100-150ms for feedback
- **Transitions:** Use macOS HIG spring curves

### Accessibility Requirements
- WCAG 2.1 AA compliant (contrast ratios ≥ 4.5:1)
- No motion > 5Hz (to avoid seizures)
- Alternative text describing the GIF content
- Reduced motion alternative available

### Acceptance Criteria
- [ ] GIF loads in < 3 seconds on 4G connection
- [ ] File size ≤ 3MB
- [ ] All text legible at 100% zoom
- [ ] Smooth playback at 15fps minimum
- [ ] No visual artifacts or color banding
- [ ] Matches brand guidelines

---

## Part 2: Social Preview Image

### Purpose
1280x640 pixel image for Twitter/X, LinkedIn, and other social platforms. Drives clicks from social media to the GitHub repo.

### Dimensions
- **Size:** 1280x640 pixels (2:1 aspect ratio)
- **Format:** PNG or JPEG, optimized for web
- **File size:** ≤ 200KB

### Composition

#### Left Panel (60% width) - Visual Demo
- Split into two stacked sections:
  - **Top (40%):** Dictation in action - code editor with dictated text appearing
  - **Bottom (60%):** Clipboard panel with diverse content types

#### Right Panel (40% width) - Value Proposition
- **Headline:** "Uttrflow" (large, bold, 64pt)
- **Tagline:** "Dictate. Paste. Create." (18pt, medium)
- **Key features (3 bullet points, 14pt):**
  - 🎙️ On-device dictation
  - 📋 Smart clipboard history
  - ⇥ AI code suggestions
- **CTA:** "Get it on GitHub" (12pt, blue, link to repo)

#### Background
- Subtle gradient: Primary green → white
- Optional: Faint U-shaped line (brand mark) in background

### Content Examples

#### Dictation Section
```swift
func calculateTotal(items: [Item]) -> Decimal {
    // sum all item prices and apply tax
}
```

#### Clipboard Section
```
┌─────────────────────────────────┐
│ 🔍 Search: pg                   │
├─────────────────────────────────┤
│ 1. SELECT * FROM users WHERE... │ [SQL]
│ 2. sk-••••••••••••••••••        │ [API Key]
│ 3. /Users/naveenbhatt/...       │ [File]
│ 4. func fetchUser(id: Int)      │ [Code]
└─────────────────────────────────┘
```

### Acceptance Criteria
- [ ] Legible at mobile screen sizes
- [ ] Text contrast ≥ 4.5:1
- [ ] CTA button is clickable-sized (44x44pt min)
- [ ] Optimized for web (compressed without quality loss)
- [ ] Works on dark and light backgrounds

---

## Production Workflow

### Asset Creation
1. **Design phase:** Create in Figma/Photoshop with exact specs
2. **Animation phase:** GIF created in After Effects or Procreate
3. **Optimization:** Use ImageOptim or similar for final compression
4. **QA:** Preview on multiple devices and screen sizes

### File Organization
```
Docs/media/
├── readme-banner.gif          # Main demo GIF (replaces readme-banner.png)
├── readme-banner.gif-preview  # 800x450 preview for quick loading
├── social-preview.png         # 1280x640 social image
└── old-readme-banner.png      # Keep for reference
```

### README Integration
Replace the banner image section in README.md:

```markdown
<p align="center">
  <a href="https://uttrflow.com">
    <img src="Docs/media/readme-banner.gif" width="880"
         alt="Uttrflow. Hold Control and Option, talk, and your words land at your cursor in any app.">
  </a>
</p>
```

---

## Growth Impact

This media update directly supports the **100 stars + 100 contributors** goal by:

1. **Visual storytelling:** GIFs convert 3x better than static images on GitHub
2. **Social shareability:** Social preview drives external traffic
3. **First impression:** Hero content must communicate value in < 3 seconds
4. **Platform compliance:** Meets GitHub's recommended image sizes

---

## Next Steps

1. **Block 1:** Create dictation demo animation (6-8 seconds)
2. **Block 2:** Create clipboard demo animation (4-6 seconds)
3. **Block 3:** Composite into final GIF
4. **Block 4:** Design social preview image
5. **Block 5:** Optimize and test
6. **Block 6:** Update README and verify

**Estimated timeline:** 3-5 days for complete asset production

---

## Notes for Implementation

- Use the existing color palette and design tokens
- Maintain consistency with macOS HIG guidelines
- Ensure all animations feel natural, not robotic
- Test GIF playback across browsers before finalizing
- Consider adding a subtle fade-in at the start of the GIF
