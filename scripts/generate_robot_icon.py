import os
from PIL import Image, ImageDraw

os.makedirs("assets/icon", exist_ok=True)
size = 1024
img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# خلفية متدرجة ناعمة بزوايا دائرية
for y in range(size):
    r = int(63 + (103 - 63) * (y / size))
    g = int(81 + (58 - 81) * (y / size))
    b = int(181 + (183 - 181) * (y / size))
    draw.line([(0, y), (size, y)], fill=(r, g, b, 255))

# هوائي الروبوت العلوي
draw.rectangle([498, 175, 526, 265], fill=(224, 231, 255, 255))
draw.ellipse([472, 130, 552, 210], fill=(255, 213, 79, 255))

# أذنا الروبوت الجانبيتان
draw.rounded_rectangle([205, 420, 265, 570], radius=28, fill=(197, 202, 233, 255))
draw.rounded_rectangle([759, 420, 819, 570], radius=28, fill=(197, 202, 233, 255))

# رأس الروبوت الأبيض اللطيف
draw.rounded_rectangle([250, 260, 774, 710], radius=140, fill=(255, 255, 255, 255))

# شاشة الوجه الداكنة داخل الرأس
draw.rounded_rectangle([315, 335, 709, 595], radius=95, fill=(26, 35, 126, 255))

# عينا الروبوت المضيئتان + لمعة لطيفة
draw.ellipse([380, 405, 470, 495], fill=(100, 255, 218, 255))
draw.ellipse([554, 405, 644, 495], fill=(100, 255, 218, 255))
draw.ellipse([402, 422, 428, 448], fill=(255, 255, 255, 255))
draw.ellipse([576, 422, 602, 448], fill=(255, 255, 255, 255))

# ابتسامة لطيفة
draw.arc([455, 495, 569, 560], start=15, end=165, fill=(100, 255, 218, 255), width=14)

# ربطة عنق / جسم صغير أسفل الرأس
draw.rounded_rectangle([365, 735, 659, 865], radius=65, fill=(232, 234, 246, 255))
draw.ellipse([482, 775, 542, 835], fill=(255, 193, 7, 255))

img.save("assets/icon/robot_icon.png")
print("Generated assets/icon/robot_icon.png successfully!")
