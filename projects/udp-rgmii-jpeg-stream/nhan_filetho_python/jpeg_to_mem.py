with open("test_small.jpg", "rb") as f:
    data = f.read()

with open("jpeg.mem", "w") as f:
    for b in data:
        f.write(f"{b:02X}\n")