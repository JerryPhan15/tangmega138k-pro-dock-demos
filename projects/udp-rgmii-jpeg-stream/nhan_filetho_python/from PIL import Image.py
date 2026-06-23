from PIL import Image

img = Image.open("test_anh_640x480.jpg").convert("RGB")
img.save("test_small.jpg", format="JPEG", quality=50, optimize=True, progressive=False)