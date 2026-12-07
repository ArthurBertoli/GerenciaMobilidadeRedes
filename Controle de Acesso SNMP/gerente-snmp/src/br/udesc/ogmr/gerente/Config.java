package br.udesc.ogmr.gerente;

import java.io.IOException;
import java.net.URISyntaxException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Lê o arquivo .env do projeto (credenciais do banco), que fica fora do Git.
 *
 * Onde procura, nesta ordem:
 * <ol>
 *   <li>o caminho da variável de ambiente GERENTE_ENV;</li>
 *   <li>a raiz do projeto, deduzida a partir do jar (gerente-snmp/dist/../../.env);</li>
 *   <li>o .env da pasta atual.</li>
 * </ol>
 */
final class Config {

    private final Map<String, String> valores;
    private final Path origem;

    private Config(Map<String, String> valores, Path origem) {
        this.valores = valores;
        this.origem = origem;
    }

    static Config carregar() throws IOException {
        for (Path candidato : candidatos()) {
            if (candidato != null && Files.isRegularFile(candidato)) {
                return new Config(ler(candidato), candidato);
            }
        }
        throw new IOException("arquivo .env não encontrado (defina GERENTE_ENV ou crie o .env na raiz do projeto)");
    }

    String obter(String chave) throws IOException {
        String v = valores.get(chave);
        if (v == null || v.isEmpty()) {
            throw new IOException("variável " + chave + " ausente em " + origem);
        }
        return v;
    }

    String obter(String chave, String padrao) {
        String v = valores.get(chave);
        return v == null || v.isEmpty() ? padrao : v;
    }

    private static List<Path> candidatos() {
        String var = System.getenv("GERENTE_ENV");
        Path doJar = null;
        try {
            Path jar = Path.of(Config.class.getProtectionDomain().getCodeSource().getLocation().toURI());
            // .../gerente-snmp/dist/gerente-snmp.jar  ->  .../.env
            Path dist = jar.getParent();
            if (dist != null && dist.getParent() != null && dist.getParent().getParent() != null) {
                doJar = dist.getParent().getParent().resolve(".env");
            }
        } catch (URISyntaxException | SecurityException | NullPointerException e) {
            doJar = null;
        }
        return java.util.Arrays.asList(var == null ? null : Path.of(var), doJar, Path.of(".env"));
    }

    private static Map<String, String> ler(Path arquivo) throws IOException {
        Map<String, String> m = new HashMap<>();
        for (String linha : Files.readAllLines(arquivo, StandardCharsets.UTF_8)) {
            String l = linha.strip();
            if (l.isEmpty() || l.startsWith("#")) {
                continue;
            }
            int igual = l.indexOf('=');
            if (igual > 0) {
                m.put(l.substring(0, igual).strip(), l.substring(igual + 1).strip());
            }
        }
        return m;
    }
}
