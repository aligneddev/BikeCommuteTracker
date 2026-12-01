import { afterEach, describe, expect, it, vi } from "vitest";
import { ImageRejectedError, MAX_STORED_BYTES, MAX_UPLOAD_BYTES, shrinkImage } from "./shrinkImage";

function fileOf(size: number, type: string): File {
  return new File([new Uint8Array(size)], "pic", { type });
}

afterEach(() => vi.restoreAllMocks());

describe("shrinkImage", () => {
  it.each(["image/jpeg", "image/png", "image/webp"])("accepts a small %s untouched", async (type) => {
    const file = fileOf(1000, type);
    expect(await shrinkImage(file)).toBe(file);
  });

  it("rejects unsupported types", async () => {
    await expect(shrinkImage(fileOf(10, "image/gif"))).rejects.toBeInstanceOf(ImageRejectedError);
  });

  it("rejects files over 10 MB", async () => {
    await expect(shrinkImage(fileOf(MAX_UPLOAD_BYTES + 1, "image/png"))).rejects.toBeInstanceOf(ImageRejectedError);
  });

  it("re-encodes a 6 MB image to at most 5 MB", async () => {
    vi.stubGlobal("createImageBitmap", vi.fn().mockResolvedValue({ width: 4000, height: 3000, close: vi.fn() }));
    const small = new Blob([new Uint8Array(1000)], { type: "image/jpeg" });
    const getContext = vi.fn().mockReturnValue({ drawImage: vi.fn() });
    vi.spyOn(HTMLCanvasElement.prototype, "getContext").mockImplementation(getContext);
    vi.spyOn(HTMLCanvasElement.prototype, "toBlob").mockImplementation((cb) => cb(small));

    const result = await shrinkImage(fileOf(6 * 1024 * 1024, "image/png"));

    expect(result.size).toBeLessThanOrEqual(MAX_STORED_BYTES);
    expect(result.type).toBe("image/jpeg");
    vi.unstubAllGlobals();
  });
});
