import { defineConfig } from "vite";
// base "./" deixa o app funcionar em qualquer endereço (GitHub Pages em /clareira-app/, domínio próprio, etc.)
export default defineConfig({ base: "./", build: { target: "es2020", chunkSizeWarningLimit: 600 } });
