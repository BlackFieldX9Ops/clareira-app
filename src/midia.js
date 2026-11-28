// Preparação de mídia no aparelho: reduz fotos, valida vídeos e grava áudio.
export const LIMITES = { video: 50 * 1024 * 1024, audio: 20 * 1024 * 1024, foto: 15 * 1024 * 1024 };

export function tipoDoArquivo(f) {
  if (!f) return null;
  if (f.type.startsWith("image/")) return "foto";
  if (f.type.startsWith("video/")) return "video";
  if (f.type.startsWith("audio/")) return "audio";
  return null;
}
export const extensao = (blob) => ({ "image/webp": "webp", "image/jpeg": "jpg", "image/png": "png", "image/gif": "gif", "video/mp4": "mp4", "video/webm": "webm", "video/quicktime": "mov",
  "audio/webm": "webm", "audio/ogg": "ogg", "audio/mpeg": "mp3", "audio/mp4": "m4a", "audio/aac": "aac", "audio/wav": "wav" }[(blob.type || "").split(";")[0]] || "bin");

// fotos grandes ficam com no máximo 1600 px e viram WebP/JPEG (economiza dados do celular)
export async function prepararFoto(arquivo, max = 1600) {
  if (arquivo.type === "image/gif") return arquivo;
  try {
    const bmp = await createImageBitmap(arquivo, { imageOrientation: "from-image" });
    const k = Math.min(1, max / Math.max(bmp.width, bmp.height));
    const c = document.createElement("canvas"); c.width = Math.round(bmp.width * k); c.height = Math.round(bmp.height * k);
    c.getContext("2d").drawImage(bmp, 0, 0, c.width, c.height);
    const b = await new Promise((r) => c.toBlob(r, "image/webp", 0.85));
    if (b && b.type === "image/webp" && b.size < arquivo.size) return b;
    const j = await new Promise((r) => c.toBlob(r, "image/jpeg", 0.85));
    return j && j.size < arquivo.size ? j : arquivo;
  } catch { return arquivo; }
}

export async function prepararArquivo(arquivo) {
  const tipo = tipoDoArquivo(arquivo);
  if (!tipo) throw new Error("Esse tipo de arquivo não é aceito. Envie foto, vídeo ou áudio.");
  if (arquivo.size > LIMITES[tipo]) throw new Error(`Arquivo grande demais (máximo ${Math.round(LIMITES[tipo] / 1048576)} MB para ${tipo}).`);
  const blob = tipo === "foto" ? await prepararFoto(arquivo) : arquivo;
  return { tipo, blob };
}

// gravador de áudio (MediaRecorder): webm/opus no Android/Chrome, mp4/aac no iPhone
export async function criarGravador() {
  if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === "undefined") throw new Error("Seu navegador não permite gravar áudio.");
  const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } });
  const mime = ["audio/webm;codecs=opus", "audio/webm", "audio/mp4", "audio/ogg"].find((m) => MediaRecorder.isTypeSupported?.(m)) || "";
  const rec = new MediaRecorder(stream, mime ? { mimeType: mime, audioBitsPerSecond: 64000 } : undefined);
  const partes = []; const inicio = Date.now();
  rec.ondataavailable = (e) => e.data.size && partes.push(e.data);
  rec.start(250);
  return {
    segundos: () => (Date.now() - inicio) / 1000,
    parar: () => new Promise((r) => { rec.onstop = () => { stream.getTracks().forEach((t) => t.stop()); const tipo = (rec.mimeType || "audio/webm").split(";")[0]; r(new Blob(partes, { type: tipo })); }; rec.stop(); }),
    cancelar: () => { try { rec.stop(); } catch { /* já parado */ } stream.getTracks().forEach((t) => t.stop()); },
  };
}
