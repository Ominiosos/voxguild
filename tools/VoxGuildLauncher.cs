using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;

namespace BadRollsLauncher
{
    internal static class Program
    {
        private const string RepoRoot = @"C:\Users\Leruya\antigravity\VoxGuild";
        private static readonly string ReleaseDir = Path.Combine(RepoRoot, @"client-flutter\build\windows\x64\runner\Release");
        private static readonly string AppDir = Path.Combine(RepoRoot, "BadRolls-Desktop");
        private static readonly string TargetExe = Path.Combine(AppDir, "BadRolls.exe");
        private static readonly string DefaultCloudUrl = "https://voxguild-api.onrender.com";

        [STAThread]
        private static void Main(string[] args)
        {
            try
            {
                Directory.CreateDirectory(AppDir);
                CleanupOldFiles();
                SyncLatestReleaseIfAvailable();
                EnsureServerConfig();

                if (!File.Exists(TargetExe))
                {
                    MessageBox.Show(
                        "O executável do Sussurros não foi encontrado em:\n" + TargetExe,
                        "Sussurros • Ominiosos",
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
                    "Falha ao iniciar o Sussurros:\n" + ex.Message,
                    "Sussurros • Ominiosos",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error
                );
            }
        }

        private static void CleanupOldFiles()
        {
            try
            {
                foreach (string oldFile in Directory.GetFiles(AppDir, "*_old_*", SearchOption.AllDirectories))
                {
                    try { File.Delete(oldFile); } catch { }
                }
            }
            catch { }
        }

        private static void SyncLatestReleaseIfAvailable()
        {
            string releaseExe = Path.Combine(ReleaseDir, "BadRolls.exe");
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
                var srcExe = new FileInfo(releaseExe);
                var dstExe = new FileInfo(TargetExe);
                needsSync = srcInfo.LastWriteTimeUtc > dstInfo.LastWriteTimeUtc.AddSeconds(1)
                            || srcInfo.Length != dstInfo.Length
                            || srcExe.LastWriteTimeUtc > dstExe.LastWriteTimeUtc.AddSeconds(1)
                            || srcExe.Length != dstExe.Length;
            }

            if (!needsSync)
            {
                return;
            }

            try
            {
                CopyDirectoryWithRenameFallback(ReleaseDir, AppDir);
            }
            catch
            {
            }
        }

        private static void CopyDirectoryWithRenameFallback(string sourceDir, string destDir)
        {
            Directory.CreateDirectory(destDir);

            foreach (string filePath in Directory.GetFiles(sourceDir))
            {
                string fileName = Path.GetFileName(filePath);
                if (string.Equals(fileName, "server_config.json", StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }
                if (fileName.IndexOf("_old_", StringComparison.OrdinalIgnoreCase) >= 0)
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
                    // NTFS allows renaming a running .exe/.dll so the new binary can take its place immediately!
                    try
                    {
                        if (File.Exists(destFile))
                        {
                            string moved = destFile + "_old_" + DateTime.UtcNow.Ticks;
                            File.Move(destFile, moved);
                        }
                        File.Copy(filePath, destFile, true);
                    }
                    catch
                    {
                    }
                }
            }

            foreach (string subDir in Directory.GetDirectories(sourceDir))
            {
                string subName = Path.GetFileName(subDir);
                CopyDirectoryWithRenameFallback(subDir, Path.Combine(destDir, subName));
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
