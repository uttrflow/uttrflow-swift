#!/usr/bin/env python3
"""
Generate demo GIF for Uttrflow README (UTT-1035)
Shows dictation and clipboard features
"""

import os
from PIL import Image, ImageDraw, ImageFont
import math

OUTPUT_PATH = "Docs/media/readme-banner.gif"
DURATION = 10
FPS = 15
WIDTH, HEIGHT = 1280, 720

BG_COLOR = (245, 245, 247)
PRIMARY_COLOR = (11, 127, 118)
TEXT_PRIMARY = (29, 29, 31)
TEXT_SECONDARY = (134, 134, 139)

def get_font(size):
    try:
        return ImageFont.truetype("/System/Library/Fonts/SFPro-Regular.ttf", size)
    except:
        return ImageFont.load_default()

def create_frame(frame_num):
    frame = Image.new('RGB', (WIDTH, HEIGHT), BG_COLOR)
    draw = ImageDraw.Draw(frame)
    
    # Gradient background
    for x in range(WIDTH):
        y_pos = int(HEIGHT * 0.1 * (1 - x / WIDTH))
        draw.rectangle([(0, y_pos), (WIDTH, HEIGHT)], fill=(200, 200, 210))
    
    dictation_start = 3
    clipboard_start = 7
    
    if frame_num < dictation_start * FPS:
        render_dictation(draw, frame_num, FPS)
    elif frame_num < clipboard_start * FPS:
        render_clipboard(draw, frame_num, FPS)
    else:
        render_combined(draw, frame_num, FPS)
    
    return frame

def render_dictation(draw, frame_num, fps):
    # Code editor
    editor_x, editor_y = 400, 150
    draw.rectangle([(editor_x, editor_y), (editor_x + 800, editor_y + 500)], 
                   outline=TEXT_SECONDARY, width=2)
    draw.rectangle([(editor_x, editor_y), (editor_x + 200, editor_y + 30)], 
                   fill=(50, 50, 55))
    draw.text((editor_x + 20, editor_y + 10), "Uttrflow Demo", fill=TEXT_PRIMARY, font=get_font(14))
    
    # Code text
    y_offset = editor_y + 60
    draw.text((editor_x + 40, y_offset), "func fetchUser(id: Int) -> User {", fill=TEXT_PRIMARY, font=get_font(14))
    draw.text((editor_x + 40, y_offset + 22), "    // fetch the user", fill=TEXT_SECONDARY, font=get_font(14))
    draw.text((editor_x + 40, y_offset + 44), "}", fill=TEXT_PRIMARY, font=get_font(14))
    
    # Microphone meter
    if frame_num >= fps:
        meter_x, meter_y = WIDTH - 80, HEIGHT // 2
        draw.rectangle([(meter_x - 20, meter_y - 40), (meter_x + 20, meter_y + 40)], 
                       outline=PRIMARY_COLOR, width=3)
        for i in range(5):
            bar_h = 20 + 20 * abs(math.sin((frame_num - fps) * 0.3))
            draw.rectangle([(meter_x - 10, meter_y - 20 + i * 12), 
                          (meter_x + 10, meter_y - 20 + i * 12 + bar_h)], fill=PRIMARY_COLOR)
        draw.text((meter_x - 40, meter_y + 60), "⌃ ⌥ Hold", fill=TEXT_PRIMARY, font=get_font(14))

def render_clipboard(draw, frame_num, fps):
    # Code editor
    editor_x, editor_y = 400, 150
    draw.rectangle([(editor_x, editor_y), (editor_x + 800, editor_y + 400)], 
                   outline=TEXT_SECONDARY, width=2)
    
    # Clipboard panel
    panel_x, panel_y = WIDTH - 320, 180
    draw.rectangle([(panel_x, panel_y), (panel_x + 280, panel_y + 420)], 
                   outline=TEXT_SECONDARY, width=2)
    draw.rectangle([(panel_x, panel_y), (panel_x + 280, panel_y + 40)], 
                   fill=(60, 60, 65))
    draw.text((panel_x + 20, panel_y + 15), "📋 Clipboard", fill=TEXT_PRIMARY, font=get_font(16))
    draw.text((panel_x + 20, panel_y + 45), "🔍 Search: pg", fill=TEXT_SECONDARY, font=get_font(12))
    
    items = [
        ("SELECT * FROM users", panel_y + 70, "📄"),
        ("sk-•••••••••••••••", panel_y + 110, "🔑"),
        ("/Users/naveenbhatt/", panel_y + 150, "📁"),
    ]
    
    for i, (text, y, icon) in enumerate(items):
        draw.text((panel_x + 20, y), icon, fill=PRIMARY_COLOR, font=get_font(14))
        draw.text((panel_x + 60, y), text, fill=TEXT_PRIMARY, font=get_font(12))

def render_combined(draw, frame_num, fps):
    mid_x = WIDTH // 2
    
    # Left - Dictation
    draw.rectangle([(0, 0), (mid_x, HEIGHT)], fill=BG_COLOR)
    draw.rectangle([(mid_x - 100, HEIGHT // 2 - 150), (mid_x + 100, HEIGHT // 2 + 100)], 
                   outline=TEXT_SECONDARY, width=2)
    draw.text((mid_x, HEIGHT // 2 - 130), "func fetchUser(id: Int) -> User {", 
              fill=TEXT_PRIMARY, font=get_font(14))
    draw.text((mid_x, HEIGHT // 2 - 108), "    // fetch the user", fill=TEXT_SECONDARY, font=get_font(14))
    
    # Right - Clipboard
    draw.rectangle([(mid_x, 0), (WIDTH, HEIGHT)], fill=BG_COLOR)
    panel_x, panel_y = mid_x + 20, HEIGHT // 2 - 120
    draw.rectangle([(panel_x, panel_y), (panel_x + 200, panel_y + 200)], 
                   outline=TEXT_SECONDARY, width=2)
    draw.rectangle([(panel_x, panel_y), (panel_x + 200, panel_y + 25)], 
                   fill=(60, 60, 65))
    draw.text((panel_x + 10, panel_y + 10), "📋 Clipboard", fill=TEXT_PRIMARY, font=get_font(14))
    
    items = [
        ("SELECT * FROM users", panel_y + 40, "📄"),
        ("sk-•••••••••••••••", panel_y + 80, "🔑"),
    ]
    
    for i, (text, y, icon) in enumerate(items):
        draw.text((panel_x + 10, y), icon, fill=PRIMARY_COLOR, font=get_font(12))
        draw.text((panel_x + 35, y), text, fill=TEXT_PRIMARY, font=get_font(11))

def main():
    print("Creating frames...")
    frames = [create_frame(i) for i in range(DURATION * FPS)]
    print(f"Created {len(frames)} frames")
    
    frames[0].save(
        OUTPUT_PATH,
        save_all=True,
        append_images=frames[1:],
        duration=1000 // FPS,
        loop=0,
        optimize=True
    )
    
    file_size = os.path.getsize(OUTPUT_PATH)
    print(f"✓ GIF created: {file_size / 1024:.2f} KB")
    print(f"Output: {OUTPUT_PATH}")

if __name__ == "__main__":
    main()
