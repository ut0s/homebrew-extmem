class Extmem < Formula
  desc "Local external memory service with semantic search"
  homepage "https://github.com/ut0s/homebrew-extmem"
  url "https://github.com/ut0s/homebrew-extmem/releases/download/v0.1.3/extmem-v0.1.3.tar.gz"
  version "0.1.3"
  sha256 "56c785e43b31a3908282814876f3e7a3079d8ff0f8dc6b682254e824dd2e8bc3"
  license :cannot_represent
  revision 1

  depends_on "bun"
  depends_on "sqlite"
  depends_on "node" => :build
  depends_on "pnpm" => :build
  depends_on "python@3.13" => :build

  def install
    ENV.prepend_path "PATH", Formula["node"].opt_bin
    ENV["npm_config_python"] = (Formula["python@3.13"].opt_bin/"python3.13").to_s
    system Formula["pnpm"].opt_bin/"pnpm", "install", "--prod", "--frozen-lockfile"

    libexec.install "dist", "node_modules", "package.json", "public", "plugins", "scripts"
    chmod 0555, libexec/"dist/cli.js"
    (bin/"extmem").write <<~SH
      #!/bin/sh
      exec "#{Formula["bun"].opt_bin}/bun" "#{opt_libexec}/dist/cli.js" "$@"
    SH
    chmod 0555, bin/"extmem"
  end

  def post_install
    (var/"extmem").mkpath
    (var/"log").mkpath
    (etc/"extmem").mkpath
    config = etc/"extmem/config.json"
    config.write(JSON.pretty_generate({ dataPath: (var/"extmem").to_s })) unless config.exist?
  end

  service do
    run [opt_bin/"extmem", "--config", etc/"extmem/config.json", "--port", "43111"]
    working_dir var/"extmem"
    environment_variables PATH: std_service_path_env, EXTMEM_NO_OPEN: "1"
    keep_alive true
    log_path var/"log/extmem.log"
    error_log_path var/"log/extmem-error.log"
  end

  def caveats
    <<~EOS
      Web service: brew services start extmem (http://127.0.0.1:43111)
      Configuration: #{etc}/extmem/config.json
      Default data: #{var}/extmem
      Existing data is not migrated automatically. Set dataPath before starting.
      MCP stdio: extmem mcp --config #{etc}/extmem/config.json
    EOS
  end

  test do
    assert_match "Usage:", shell_output("#{bin}/extmem --help")

    port = free_port
    pid = fork do
      ENV["EXTMEM_NO_OPEN"] = "1"
      exec (bin/"extmem").to_s, "--config", (testpath/"config.json").to_s, "--port", port.to_s
    end
    begin
      response = nil
      30.times do
        response = shell_output("curl -sf --max-time 1 http://127.0.0.1:#{port}/api/memos || true")
        break if response.include?("[")

        sleep 0.2
      end
      assert_match "[", response
    ensure
      begin
        Process.kill("TERM", pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
        nil
      end
    end
  end
end
