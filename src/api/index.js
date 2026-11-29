// Escolhe o backend: Supabase quando as variáveis existem; senão, modo demonstração (dados só neste aparelho).
import { criarApiSupabase } from "./supabase.js";
import { criarApiDemo } from "./demo.js";

const url = import.meta.env.VITE_SUPABASE_URL, chave = import.meta.env.VITE_SUPABASE_ANON_KEY;
// build com --mode demo é SEMPRE demonstração, mesmo se o ambiente tiver as variáveis do Supabase (proteção para os testes)
export const api = import.meta.env.MODE !== "demo" && url && chave ? criarApiSupabase(url, chave) : criarApiDemo();
