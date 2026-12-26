using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;

namespace VoxGuildLauncher
{
    internal static class Program
    {
        private const string RepoRoot = @"C:\Users\Leruya\antigravity\VoxGuild";
        private static readonly string ReleaseDir = Path.Combine(RepoRoot, @"client-flutter\build\windows\x64\runner\Release");
        private static readonly string AppDir = Path.Combine(RepoRoot, "VoxGuild-Desktop");
        private static readonly string TargetExe = Path.Combine(AppDir, "voxguild.exe");
        private static readonly string DefaultCloudUrl = "https://voxguild-api.onrender.com";

        [STAThread]
        private static void Main(string[] args)
        {
            try
            {
                Directory.CreateDirectory(AppDir);
                SyncLatestReleaseIfAvailable();
                EnsureServerConfig();

                if (!File.Exists(TargetExe))
                {
                    MessageBox.Show(
                        "O executável do VoxGuild não foi encontrado em:\n" + TargetExe,
                        "VoxGuild Launcher",
                        MessageBoxButtons.OK,
                        MessageBoxIcon.Warning
                    );
                    return;
                }

                var psi = new ProcessStartInfo
                {
                    FileName = TargetExe,
                    WorkingDirectory = AppDir,
                    Arguments = args != null && args.Length > 0 ? string.Join(" ", args) : "",
                    UseShellExecute = true
                };
                Process.Start(psi);
            }
            catch (Exception ex)
            {
                MessageBox.Show(
                    "Falha ao iniciar o VoxGuild:\n" + ex.Message,
                    "VoxGuild Launcher",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error
                );
            }
        }

        private static void SyncLatestReleaseIfAvailable()
        {
            string releaseExe = Path.Combine(ReleaseDir, "voxguild.exe");
            string releaseAot = Path.Combine(ReleaseDir, @"data\app.so");
            string installedAot = Path.Combine(AppDir, @"data\app.so");

            if (!File.Exists(releaseExe) || !File.Exists(releaseAot))
            {
                return;
            }

            bool needsSync = !File.Exists(TargetExe) || !File.Exists(installedAot);
            if (!needsSync)
            {
                var srcInfo = new FileInfo(releaseAot);
                var dstInfo = new FileInfo(installedAot);
                needsSync = srcInfo.LastWriteTimeUtc > dstInfo.LastWriteTimeUtc.AddSeconds(1)
                            || srcInfo.Length != dstInfo.Length;
            }

            if (!needsSync)
            {
                return;
            }

            try
            {
                CopyDirectory(ReleaseDir, AppDir);
            }
            catch
            {
                // Se uma instância do VoxGuild já estiver aberta usando as DLLs, apenas abre uma nova janela sem travar
            }
        }

        private static void CopyDirectory(string sourceDir, string destDir)
        {
            Directory.CreateDirectory(destDir);

            foreach (string filePath in Directory.GetFiles(sourceDir))
            {
                string fileName = Path.GetFileName(filePath);
                if (string.Equals(fileName, "server_config.json", StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }
                if (fileName.StartsWith("voxguild_old_", StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                string destFile = Path.Combine(destDir, fileName);
                try
                {
                    File.Copy(filePath, destFile, true);
                }
                catch
                {
                }
            }

            foreach (string subDir in Directory.GetDirectories(sourceDir))
            {
                string subName = Path.GetFileName(subDir);
                CopyDirectory(subDir, Path.Combine(destDir, subName));
            }
        }

        private static void EnsureServerConfig()
        {
            string cfgPath = Path.Combine(AppDir, "server_config.json");
            if (!File.Exists(cfgPath))
            {
                string json = "{\n  \"apiBaseUrl\": \"" + DefaultCloudUrl + "\"\n}\n";
                File.WriteAllText(cfgPath, json, new UTF8Encoding(false));
            }
        }
    }
}
