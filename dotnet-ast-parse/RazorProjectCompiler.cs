using Microsoft.AspNetCore.Razor.Language;
using System.IO;

namespace Veracode.DotNet.Ast.Parse
{
	internal class RazorProjectCompiler
	{
		readonly private string _rootDirectoryPath;
		readonly private string _outputDirectoryPath;
		readonly private RazorProjectEngine _engine;

		public RazorProjectCompiler(string rootDirectoryPath) : this(rootDirectoryPath, rootDirectoryPath) {}

		public RazorProjectCompiler(string rootDirectoryPath, string outputDirectoryPath)
		{
			_rootDirectoryPath = rootDirectoryPath;
			_outputDirectoryPath = outputDirectoryPath;

			_engine = RazorProjectEngine.Create(RazorConfiguration.Default, RazorProjectFileSystem.Create(_rootDirectoryPath), builder =>
			{
				Microsoft.AspNetCore.Mvc.Razor.Extensions.RazorExtensions.Register(builder);
			});
		}

		public int ParseRazorFileSystem()
		{
			int result = 0;
			foreach (var item in _engine.FileSystem.EnumerateItems("/"))
			{
				result &= ParseRazorSourceFile(item);
			}
			return result;
		}

		public int ParseRazorSourceFile(string razorSourceFilePath)
		{
			return ParseRazorSourceFile(_engine.FileSystem.GetItem(Path.IsPathFullyQualified(razorSourceFilePath)
				? Path.GetRelativePath(_rootDirectoryPath, razorSourceFilePath)
				: razorSourceFilePath));
		}

		public int ParseRazorSourceFile(RazorProjectItem item)
		{
			return ParseRazorSourceFile(item, $"{Path.Combine(_outputDirectoryPath, item.RelativePhysicalPath)}.bin");
		}

		public int ParseRazorSourceFile(RazorProjectItem item, string outputFilePath)
		{
			Console.WriteLine($"Parsing file: {item.FilePath}");

			RazorCodeDocument codeDocument = _engine.Process(new FileSystemRazorProjectItemWrapper(item));
			RazorCSharpDocument cSharpDocument = codeDocument.GetCSharpDocument();

			if (cSharpDocument.Diagnostics.Any(d => d.Severity == RazorDiagnosticSeverity.Error))
			{
				var errors = string.Join(Environment.NewLine, cSharpDocument.Diagnostics
					.Where(d => d.Severity == RazorDiagnosticSeverity.Error)
					.Select(d => d.GetMessage()));
				Console.WriteLine($"Razor parse error(s):{Environment.NewLine}{errors}");
			}

			// Ensure output directory exists
			var outputDirectoryPath = Path.GetDirectoryName(outputFilePath);
			if (!string.IsNullOrEmpty(outputDirectoryPath))
			{
				Directory.CreateDirectory(outputDirectoryPath);
			}

			var csPath = Path.ChangeExtension(outputFilePath, ".g.cs");
			File.WriteAllText(csPath, cSharpDocument.GeneratedCode);
			return new CSharpCompiler(csPath, outputFilePath).ParseCSharpSourceFile();
		}

		private sealed class FileSystemRazorProjectItemWrapper : RazorProjectItem
		{
			private readonly RazorProjectItem _source;

			internal FileSystemRazorProjectItemWrapper(RazorProjectItem item)
			{
				_source = item;

				// Mask the full name since we don't want a developer's local file paths to be committed.
				PhysicalPath = _source.RelativePhysicalPath;
			}

			public override string BasePath => _source.BasePath;

			public override string FilePath => _source.FilePath;
			public override string PhysicalPath { get; }
			public override bool Exists => _source.Exists;
			public override Stream Read() => _source.Read();
		}
	}
}
