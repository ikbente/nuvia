#!/usr/bin/env python3
"""Prepares everything the food scanner needs to run SigLIP 2. Runs on GitHub (ios.yml), because it
downloads 1.5 GB. The results are too large for the repository and are ignored by Git.

Writes:
  Nuvia/Resources/SigLIP/  the Core ML image encoder, and Nuvia's food names turned into vectors
  NuviaTests/Reference/    Google's original model applied to Nuvia's photos, to test the app against

The app only compares a photo with the prepared vectors, so it needs no text encoder (1 GB).
"""
import hashlib
import json
import os
import pathlib
import shutil
import sys

import numpy as np
import torch
from huggingface_hub import hf_hub_download
from PIL import Image
from tokenizers import Tokenizer
from transformers import AutoModel

# Fixed revisions and checksums: a changed file stops the build.
GOOGLE = ("google/siglip2-base-patch16-224", "75de2d55ec2d0b4efc50b3e9ad70dba96a7b2fa2", {
    "config.json": None,
    "model.safetensors": "612923381c76ec5a9bed335d1c48827e3f2e506ac31b044b63b2031fadee6a0b",
    "tokenizer.json": "cb9140fae3ac5122c972d37adf83e1248471a38147ad76f8215c8872c6fd8322",
})
PACKAGE = "ViT-B-16-SigLIP2_image_8bit.mlpackage"
COREML = ("batmac/ViT-B-16-SigLIP2-Image-CoreML", "6333bc052ea377c205a4b93a23d41d072abc71b3", {
    "LICENSE": None,
    f"{PACKAGE}/Manifest.json": None,
    f"{PACKAGE}/Data/com.apple.CoreML/model.mlmodel":
        "aa79445966ba6c962119239ca1c62d4bfe2794e8d57906b243c13eaca8ba1418",
    f"{PACKAGE}/Data/com.apple.CoreML/weights/weight.bin":
        "5fa8357a00094e3ab1707eac080998f4564c415af2ce9930937b863e4312102c",
})

# How a food's names become its score: "name" uses the English name only, "mean" one average of
# all its names, "best" the name that fits the photo best.
STRATEGY = "best"


def download(source, folder):
    repository, revision, files = source
    for name, checksum in files.items():
        path = hf_hub_download(repository, name, revision=revision, local_dir=folder)
        if checksum and hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest() != checksum:
            sys.exit(f"Unexpected content: {repository}/{name}")


def normalized(vectors):
    return vectors / np.linalg.norm(vectors, axis=-1, keepdims=True)


def features(output):
    """Newer versions of transformers wrap the vectors."""
    return getattr(output, "pooler_output", output).float().numpy()


def text_vectors(model, tokenizer, texts):
    result = []
    for start in range(0, len(texts), 64):
        # The model was trained on lower case. Python turns "İ" into two characters.
        batch = [f"this is a photo of {text.replace('İ', 'i').lower()}." for text in texts[start:start + 64]]
        ids = [encoding.ids for encoding in tokenizer.encode_batch(batch)]
        assert all(1 in row and 2 not in row and len(row) == 64 for row in ids), "Unexpected tokens"
        result.append(features(model.get_text_features(input_ids=torch.tensor(ids))))
    return normalized(np.concatenate(result))


def image_vectors(model, paths):
    result = []
    for path in paths:
        picture = Image.open(path).convert("RGB").resize((224, 224), Image.BILINEAR)
        pixels = torch.tensor(np.asarray(picture), dtype=torch.float32).permute(2, 0, 1) / 127.5 - 1
        result.append(features(model.get_image_features(pixel_values=pixels[None])))
    return normalized(np.concatenate(result))


def rows(model, tokenizer, foods, strategy):
    """The vectors, and for each one the position of its food."""
    names = [list(dict.fromkeys([food["name"], food["nameFR"], *food["aliases"]])) for food in foods]
    if strategy == "name":
        return text_vectors(model, tokenizer, [food["name"] for food in foods]), list(range(len(foods)))
    owners = [index for index, texts in enumerate(names) for _ in texts]
    vectors = text_vectors(model, tokenizer, [text for texts in names for text in texts])
    if strategy == "best":
        return vectors, owners
    owner = np.array(owners)
    means = np.stack([vectors[owner == index].mean(axis=0) for index in range(len(foods))])
    return normalized(means), list(range(len(foods)))


def ranks(photos, truth, vectors, owners, count):
    """For each photo, how many foods score better than the right one."""
    scores = np.full((len(photos), count), -2.0, dtype=np.float32)
    for row, owner in enumerate(owners):
        scores[:, owner] = np.maximum(scores[:, owner], photos @ vectors[row])
    return (scores > scores[np.arange(len(photos)), truth][:, None]).sum(axis=1)


def main():
    root = pathlib.Path(__file__).resolve().parent.parent
    cache = pathlib.Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "siglip"
    models, reference = root / "Nuvia/Resources/SigLIP", root / "NuviaTests/Reference"
    for folder in (models, reference):
        shutil.rmtree(folder, ignore_errors=True)
        folder.mkdir()

    download(COREML, cache / "coreml")
    shutil.copytree(cache / "coreml" / PACKAGE, models / "SigLIP2Image.mlpackage")
    shutil.copy(cache / "coreml/LICENSE", models / "SigLIP2-LICENSE.txt")
    download(GOOGLE, cache / "google")
    model = AutoModel.from_pretrained(cache / "google", dtype=torch.float32).eval()
    tokenizer = Tokenizer.from_file(str(cache / "google/tokenizer.json"))
    tokenizer.enable_truncation(64)
    tokenizer.enable_padding(length=64, pad_id=0, pad_token="<pad>")

    data = json.loads((root / "NuviaCore/Sources/NuviaCore/Resources/foods.json").read_text())
    foods = data if isinstance(data, list) else next(value for value in data.values() if isinstance(value, list))
    position = {food["id"]: index for index, food in enumerate(foods)}

    # Only photos of the food itself, not those that show something similar.
    lines = (root / "tools/food_data/photos.tsv").read_text().splitlines()
    exact = [line.split("\t")[0] for line in lines if not line.startswith("#") and line.split("\t")[2:3] == ["exact"]]
    folder = root / "Nuvia/Resources/FoodPhotos"
    photos = [(food, folder / f"{food}.webp") for food in exact if food in position and (folder / f"{food}.webp").exists()]

    with torch.no_grad():
        pictures = image_vectors(model, [path for _, path in photos])
        truth = np.array([position[food] for food, _ in photos])
        dishes = np.array([foods[index]["kind"] != "ingredient" for index in truth])
        report = [f"{len(photos)} photos, {len(foods)} foods to choose from, {dishes.sum()} photos of dishes", "",
                  "| Names | First | In first five | Dishes first | Dishes in first five |", "|---|---|---|---|---|"]
        for strategy in ("name", "mean", "best"):
            vectors, owners = rows(model, tokenizer, foods, strategy)
            rank = ranks(pictures, truth, vectors, owners, len(foods))
            values = [(rank < 1).mean(), (rank < 5).mean(), (rank[dishes] < 1).mean(), (rank[dishes] < 5).mean()]
            report.append(f"| {strategy} | " + " | ".join(f"{value:.1%}" for value in values) + " |")
            if strategy == STRATEGY:
                chosen, top_five = (vectors, owners), float((rank < 5).mean())
                missed = [f"{food} ({place + 1})" for (food, _), place in zip(photos, rank) if place >= 5]

    vectors, owners = chosen
    vectors.astype("<f4").tofile(models / "vectors.bin")
    # For each vector, the position of its food: a food has one vector per name.
    (models / "index.json").write_text(json.dumps({"foods": [food["id"] for food in foods], "owners": owners}))
    pictures.astype("<f4").tofile(reference / "pictures.bin")
    (reference / "photos.json").write_text(json.dumps({"ids": [food for food, _ in photos], "topFive": top_five}))

    report += ["", f"Used: {STRATEGY}. Not in the first five: {', '.join(missed)}"]
    print("\n".join(report))
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as file:
            file.write("## Google's original model on Nuvia's photos\n\n" + "\n".join(report) + "\n")


main()
