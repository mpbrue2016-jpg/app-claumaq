/** Subcategorias por categoria. A ordem das regras importa: vale a primeira que combinar com o nome. */
const RULES: Record<string, Array<[string, RegExp]>> = {
  Refrigeração: [
    ["Buffets Frios", /buffet/],
    ["Cervejeiras", /cervejeira/],
    ["Minicâmaras", /minicamara/],
    ["Açougue", /acougue|carnes e aves/],
    ["Balcões", /balcao/],
    ["Conservadores e Ilhas", /conservador|ilha/],
    ["Vitrines Refrigeradas", /vitrine/],
    ["Expositores e Visa Coolers", /expositor|visacooler|visa cooler/],
    ["Geladeiras e Pass-Through", /geladeira|refrigerador|pass-through/],
  ],
  Cocção: [
    ["Buffets", /buffet|rechaud|marmiteiro/],
    ["Vitrines Aquecidas", /vitrine/],
    ["Estufas e Pass-Through", /estufa|pass-through|secador de pastel/],
    ["Fornos de Pizza", /forno de pizza/],
    ["Fornos", /forno/],
    ["Fogões", /fogao/],
    ["Chapas, Sanduicheiras e Churrasqueiras", /chapeira|chapa|sanduich|churrasqueira/],
    ["Fritadeiras e Tachos", /fritadeira|fritador|tacho/],
  ],
  Padaria: [
    ["Batedeiras", /batedeira/],
    ["Masseiras e Misturadoras", /masseira|amassadeira|misturadora/],
    ["Cilindros e Modeladoras", /cilindro|modeladora/],
    ["Fermentação e Armários", /fermentacao|armario/],
    ["Balcões Caixa", /balcao caixa/],
    ["Vitrines e Estantes", /vitrine|estante|modulo/],
  ],
  Preparação: [
    ["Fatiadores de Frios", /fatiador/],
    ["Engenhos e Garapeiras", /engenho|garapeira/],
    ["Moedores, Serras e Mixers", /moedor|serra|mixer/],
    ["Processadores", /processador/],
  ],
  Balanças: [
    ["Médicas e Antropométricas", /medica|antropometrica/],
    ["Industriais e de Plataforma", /industrial|blue|slim|plataforma/],
    ["Comerciais", /balanca/],
  ],
  Automação: [
    ["Combos", /^combo/],
    ["Impressoras e Leitores", /impressora|leitor/],
    ["Checkout e Indicadores", /checkout|indicador/],
    ["Tabelas Digitais", /tabela/],
  ],
  Empacotamento: [
    ["Seladoras a Vácuo", /seladora/],
    ["Sacos para Vácuo", /saco|bobina/],
  ],
  "Mobiliário Inox": [
    ["Mesas e Bancadas", /mesa|bancada/],
    ["Copeiras", /copeira/],
  ],
};

export const OTHER_SUBCATEGORY = "Outros";

const plain = (text: string) =>
  text
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase();

export function subcategoriesFor(category: string): string[] {
  return (RULES[category] ?? []).map(([label]) => label);
}

/** Usa a subcategoria gravada no cadastro; sem ela, deduz pelo nome. */
export function subcategoryOf(item: {
  category: string;
  name: string;
  subcategory?: string | null;
}): string {
  if (item.subcategory?.trim()) return item.subcategory.trim();
  const name = plain(item.name);
  return RULES[item.category]?.find(([, re]) => re.test(name))?.[0] ?? OTHER_SUBCATEGORY;
}
