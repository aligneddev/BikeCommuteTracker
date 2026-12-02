export const MAX_UPLOAD_BYTES = 10 * 1024 * 1024;
export const MAX_STORED_BYTES = 5 * 1024 * 1024;
export const ACCEPTED_IMAGE_TYPES = ["image/jpeg", "image/png", "image/webp"];

const MAX_DIMENSION = 1600;
const QUALITY_STEPS = [0.85, 0.7, 0.5, 0.3];

export class ImageRejectedError extends Error {}

function canvasToBlob(canvas: HTMLCanvasElement, type: string, quality: number): Promise<Blob | null> {
  return new Promise((resolve) => canvas.toBlob(resolve, type, quality));
}

/**
 * Validates a picked picture and returns a copy of at most 5 MB.
 * Files already within the limit are returned untouched; larger ones are downscaled
 * and re-encoded as JPEG (the API accepts JPEG/PNG/WebP).
 */
export async function shrinkImage(file: File): Promise<Blob> {
  if (!ACCEPTED_IMAGE_TYPES.includes(file.type)) {
    throw new ImageRejectedError("Picture must be a JPEG, PNG or WebP image.");
  }
  if (file.size > MAX_UPLOAD_BYTES) {
    throw new ImageRejectedError("Picture must be 10 MB or smaller.");
  }
  if (file.size <= MAX_STORED_BYTES) {
    return file;
  }

  const bitmap = await createImageBitmap(file);
  const scale = Math.min(1, MAX_DIMENSION / Math.max(bitmap.width, bitmap.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.max(1, Math.round(bitmap.width * scale));
  canvas.height = Math.max(1, Math.round(bitmap.height * scale));
  canvas.getContext("2d")?.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
  bitmap.close?.();

  for (const quality of QUALITY_STEPS) {
    const blob = await canvasToBlob(canvas, "image/jpeg", quality);
    if (blob && blob.size <= MAX_STORED_BYTES) {
      return blob;
    }
  }
  throw new ImageRejectedError("Picture could not be reduced below 5 MB.");
}
