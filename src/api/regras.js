// Regras iguais nos dois adaptadores (demonstração e Supabase); o banco confere de novo.
export const DURACOES_ENQUETE = [[1, "1 hora"], [6, "6 horas"], [24, "1 dia"], [72, "3 dias"], [168, "7 dias"]];
export function validarEnquete(e) {
  const op = (e?.opcoes || []).map((o) => (o || "").trim());
  if (op.length < 2 || op.length > 4 || op.some((o) => !o)) throw new Error("A enquete precisa de 2 a 4 opções preenchidas.");
  if (op.some((o) => o.length > 80)) throw new Error("Cada opção pode ter até 80 letras.");
  if (new Set(op.map((o) => o.toLowerCase())).size !== op.length) throw new Error("As opções da enquete precisam ser diferentes.");
  if (!DURACOES_ENQUETE.some(([h]) => h === e.horas)) throw new Error("Escolha quanto tempo a enquete fica aberta.");
  return op;
}
