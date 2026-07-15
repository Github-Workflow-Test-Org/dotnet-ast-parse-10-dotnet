using System.CommandLine;
using System.IO;

namespace Veracode.DotNet.Ast.View;

class DeserializeCommand : Command
{
	private readonly Argument<string> _inputArgument;
	private readonly Option<bool> _guiOption;

	public DeserializeCommand() : base("deserialize", "Deserialize a Protobuf binary AST file and display all data recursively")
	{
		_inputArgument = new Argument<string>("file");
		_inputArgument.Description = "Path to the Protobuf binary AST file to deserialize.";

		_guiOption = new Option<bool>("--gui");
		_guiOption.Description = "Display the AST in a graphical tree view window.";
		_guiOption.Aliases.Add("-g");

		this.Add(_inputArgument);
		this.Add(_guiOption);

		this.SetAction((ParseResult parseResult) =>
		{
			var inputPath = parseResult.GetValue(_inputArgument);
			var useGui = parseResult.GetValue(_guiOption);

			if (inputPath == null)
			{
				Console.Error.WriteLine("Error: File input argument is required.");
				return 1;
			}

			return Execute(inputPath, useGui);
		});
	}

	static int Execute(string astFilePath, bool useGui)
	{
		if (!File.Exists(astFilePath))
		{
			Console.Error.WriteLine($"Error: AST file not found: {astFilePath}");
			return 1;
		}

		try
		{
			using var fileStream = File.OpenRead(astFilePath);
			var syntaxTree = SyntaxTree.Parser.ParseFrom(fileStream);
			return useGui ? DisplayGui(syntaxTree) : DisplayConsole(syntaxTree);
		}
		catch (Exception ex)
		{
			Console.Error.WriteLine($"Error deserializing file: {ex.Message}");
			Console.Error.WriteLine(ex.StackTrace);
			return 1;
		}
	}

	static int DisplayGui(SyntaxTree syntaxTree)
	{
		var app = new System.Windows.Application();
		var window = new AstTreeViewWindow();
		window.LoadSyntaxTree(syntaxTree);
		window.Show();
		app.Run(window);
		return 0;
	}

	static int DisplayConsole(SyntaxTree syntaxTree)
	{
		Console.WriteLine($"Successfully deserialized AST from: {syntaxTree.SourceFilePath}");
		Console.WriteLine($"Source file: {syntaxTree.SourceFilePath}");
		Console.WriteLine($"Total nodes: {syntaxTree.TotalNodesAndTokensCount}");
		Console.WriteLine();
		Console.WriteLine("=".PadRight(80, '='));
		Console.WriteLine("AST TREE (Recursive):");
		Console.WriteLine("=".PadRight(80, '='));
		Console.WriteLine();

		if (syntaxTree.Root != null)
		{
			RenderSyntaxElement(syntaxTree.Root, 0);
		}

		return 0;
	}

	static void RenderSyntaxElement(SyntaxElement element, int indentLevel)
	{
		if (element == null) return;

		var indent = new string(' ', indentLevel * 2);
		var indentPlus = new string(' ', (indentLevel + 1) * 2);

		Console.WriteLine($"{indent}[Element]");
		Console.WriteLine($"{indentPlus}ID: {element.Id}");
		Console.WriteLine($"{indentPlus}Kind: {element.Kind}");
		Console.WriteLine($"{indentPlus}Type: {element.TypeName}");
		var lineRange = element.Location.StartLine == element.Location.EndLine
			? $"Line {element.Location.StartLine}"
			: $"Lines {element.Location.StartLine}-{element.Location.EndLine}";
		Console.WriteLine($"{indentPlus}{lineRange}, Span: {element.Location.SpanStart} - {element.Location.SpanStart + element.Location.SpanLength} (length: {element.Location.SpanLength})");

		if (element.LeadingTrivia.Count > 0)
		{
			Console.WriteLine($"{indentPlus}Leading Trivia ({element.LeadingTrivia.Count}):");
			foreach (var trivia in element.LeadingTrivia)
			{
				var triviaLineRange = trivia.Location.StartLine == trivia.Location.EndLine
					? $"Line {trivia.Location.StartLine}"
					: $"Lines {trivia.Location.StartLine}-{trivia.Location.EndLine}";
				Console.WriteLine($"{indentPlus}  - Kind: {trivia.Kind}, Text: \"{EscapeString(trivia.Text)}\", {triviaLineRange}, Span: {trivia.Location.SpanStart}-{trivia.Location.SpanStart + trivia.Location.SpanLength}");
			}
		}

		if (element.TrailingTrivia.Count > 0)
		{
			Console.WriteLine($"{indentPlus}Trailing Trivia ({element.TrailingTrivia.Count}):");
			foreach (var trivia in element.TrailingTrivia)
			{
				var triviaLineRange = trivia.Location.StartLine == trivia.Location.EndLine
					? $"Line {trivia.Location.StartLine}"
					: $"Lines {trivia.Location.StartLine}-{trivia.Location.EndLine}";
				Console.WriteLine($"{indentPlus}  - Kind: {trivia.Kind}, Text: \"{EscapeString(trivia.Text)}\", {triviaLineRange}, Span: {trivia.Location.SpanStart}-{trivia.Location.SpanStart + trivia.Location.SpanLength}");
			}
		}

		if (element.ElementCase == SyntaxElement.ElementOneofCase.Node)
		{
			Console.WriteLine($"{indentPlus}[Node with {element.Node.Children.Count} children]");
			for (int i = 0; i < element.Node.Children.Count; i++)
			{
				Console.WriteLine($"{indentPlus}--- Child {i + 1} ---");
				RenderSyntaxElement(element.Node.Children[i], indentLevel + 1);
			}
		}
		else if (element.ElementCase == SyntaxElement.ElementOneofCase.Token)
		{
			Console.WriteLine($"{indentPlus}[Token]");
			Console.WriteLine($"{indentPlus}  Text: \"{EscapeString(element.Token.Text)}\"");
		}

		Console.WriteLine();
	}

	static string EscapeString(string? str)
	{
		if (str == null) return "";
		return str.Replace("\n", "\\n")
				  .Replace("\r", "\\r")
				  .Replace("\t", "\\t")
				  .Replace("\"", "\\\"");
	}
}