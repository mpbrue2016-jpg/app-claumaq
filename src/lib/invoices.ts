export async function validateInvoiceFile(
  file: {
    name: string;
    size: number;
    slice: (start?: number, end?: number) => { text: () => Promise<string> };
    text: () => Promise<string>;
  },
  kind: "pdf" | "xml",
) {
  if (file.size === 0 || file.size > 10 * 1024 * 1024)
    throw new Error("Escolha um arquivo de até 10 MB, não vazio.");
  const start = await file.slice(0, 1024).text();
  if (kind === "pdf" && (!file.name.toLowerCase().endsWith(".pdf") || !start.startsWith("%PDF-")))
    throw new Error("Escolha um PDF válido para o DANFE.");
  if (kind === "xml") {
    if (!file.name.toLowerCase().endsWith(".xml")) throw new Error("Escolha um arquivo XML.");
    const doc = new DOMParser().parseFromString(await file.text(), "application/xml");
    if (
      doc.querySelector("parsererror") ||
      !["nfeProc", "NFe"].includes(doc.documentElement.localName)
    )
      throw new Error("Escolha um XML de NF-e válido.");
  }
}
