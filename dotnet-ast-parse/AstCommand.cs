using System.CommandLine;

namespace Veracode.DotNet.Ast.Parse;

class AstCommand : Command
{
	private static readonly HashSet<string> CSharpExtensions =
		new(StringComparer.OrdinalIgnoreCase)
		{
			".cs"
		};

	private static readonly HashSet<string> RazorExtensions = 
		new(StringComparer.OrdinalIgnoreCase)
		{
			".cshtml",
			".razor"
		};

	private readonly Argument<string> _inputArgument;
	private readonly Option<string?> _outputOption;

	public AstCommand() : base("parse", "Parse C# and Razor source files and serialize to Protobuf binary format")
	{
		_inputArgument = new Argument<string>("file");
		_inputArgument.Description = "Path to the source file(s) to parse.";

		_outputOption = new Option<string?>("--output");
		_outputOption.Description = "Output file path for the serialized Protobuf binary AST. If not specified, defaults to input filename(s) with .bin extension.";
		_outputOption.Aliases.Add("-o");

		this.Add(_inputArgument);
		this.Add(_outputOption);

		this.SetAction((ParseResult parseResult) =>
		{
			var inputPath = parseResult.GetValue(_inputArgument);
			var outputPath = parseResult.GetValue(_outputOption);

			if (inputPath == null)
			{
				Console.Error.WriteLine("Error: File input argument is required.");
				return 1;
			}

			return Execute(inputPath, outputPath);
		});
	}

	static int Execute(string inputPath, string? outputPath)
	{
		if (Directory.Exists(inputPath))
		{
			outputPath ??= inputPath;

			int exitCode = 0;
			foreach (var file in Directory.EnumerateFiles(inputPath, "*.*", SearchOption.AllDirectories))
			{
				var binPath = $"{Path.Combine(outputPath, Path.GetRelativePath(inputPath, file))}.bin";
				var ext = Path.GetExtension(file);
				if (CSharpExtensions.Contains(ext))
				{
					exitCode |= new CSharpCompiler(file, binPath).ParseCSharpSourceFile();
				}
			}

			var razorProjectCompiler = new RazorProjectCompiler(inputPath, outputPath);
			return razorProjectCompiler.ParseRazorFileSystem() | exitCode;
		}
		else if (File.Exists(inputPath))
		{
			var ext = Path.GetExtension(inputPath);
			if (CSharpExtensions.Contains(ext))
			{
				return new CSharpCompiler(inputPath, outputPath ?? $"{inputPath}.bin").ParseCSharpSourceFile();
			}
			else if (RazorExtensions.Contains(ext))
			{
				var razorProjectCompiler = new RazorProjectCompiler(Path.GetDirectoryName(inputPath)!);
				return razorProjectCompiler.ParseRazorSourceFile(Path.GetFileName(inputPath));
			}
			else
			{
				Console.Error.WriteLine($"Error: Unsupported input file '{inputPath}'.");
				return 1;
			}
		}
		else
		{
			Console.Error.WriteLine($"Error: File '{inputPath}' not found.");
			return 1;
		}
	}
}
