import json, sys, uuid, os, shutil
src, audio, video, docs = sys.argv[1:5]
segs = json.load(open(src))
def segments():
    out = []
    for i, s in enumerate(segs):
        seg = {"id": str(uuid.uuid4()).upper(), "start": s["start"], "end": s["end"],
               "text": " ".join(s["text"].split()).capitalize(),
               "reviewed": i < 4, "words": [{"start": w[0], "end": w[1], "text": w[2].strip()} for w in s["words"]]}
        if i < 6: seg["speaker"] = 0 if i % 3 == 0 else 1
        out.append(seg)
    return out
def project(name, kind, media, n, position, mtime):
    pid = str(uuid.uuid4()).upper()
    folder = os.path.join(docs, "Transcrições", pid); os.makedirs(folder, exist_ok=True)
    ext = os.path.splitext(media)[1]
    shutil.copy(media, os.path.join(folder, "midia" + ext))
    p = {"id": pid, "name": name, "mediaFile": "midia" + ext, "kind": kind, "duration": 245.1,
         "created": mtime, "modified": mtime, "speakers": ["Entrevistador", "Entrevistado"],
         "segments": segments()[:n], "position": position}
    json.dump(p, open(os.path.join(folder, "projeto.json"), "w"), ensure_ascii=False)
project("Grupo focal – Escola Estadual", "video", video, len(segs), 31.0, 830000000)
project("Entrevista 03 – Marina", "audio", audio, len(segs), 31.0, 820000000)
project("Entrevista 02 – Paulo", "audio", audio, 10, 0, 810000000)
project("Entrevista 01 – Ana", "audio", audio, 4, 0, 800000000)
