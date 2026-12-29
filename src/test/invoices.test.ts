import { describe, expect, it } from "vitest";
import { File } from "node:buffer";
import { validateInvoiceFile } from "@/lib/invoices";

describe("documentos da nota fiscal", () => {
  it("aceita DANFE em PDF e rejeita arquivo disfarçado", async () => {
    await expect(
      validateInvoiceFile(new File(["%PDF-1.7\n"], "nota.pdf"), "pdf"),
    ).resolves.toBeUndefined();
    await expect(validateInvoiceFile(new File(["imagem"], "nota.pdf"), "pdf")).rejects.toThrow();
  });
  it("aceita XML de NF-e e rejeita XML de outro documento", async () => {
    await expect(
      validateInvoiceFile(new File(["<nfeProc><NFe/></nfeProc>"], "nota.xml"), "xml"),
    ).resolves.toBeUndefined();
    await expect(validateInvoiceFile(new File(["<pedido/>"], "nota.xml"), "xml")).rejects.toThrow();
  });
});
