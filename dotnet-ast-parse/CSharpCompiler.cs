
using Google.Protobuf;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.Text;
using System.IO;

namespace Veracode.DotNet.Ast.Parse
{
	internal class CSharpCompiler
	{
		static int _currentId = 1;

		private readonly string _sourceFilePath;
		private readonly string _outputFilePath;
		private readonly string _sourceCodeText;
		private readonly int[] _lineStartPositions;

		public CSharpCompiler(string sourceFilePath, string outputFilePath)
		{
			_sourceFilePath = sourceFilePath;
			_outputFilePath = outputFilePath;
			_sourceCodeText = File.ReadAllText(_sourceFilePath);
			_lineStartPositions = BuildLineStartPositions(_sourceCodeText);
		}

		public int ParseCSharpSourceFile()
		{
			try
			{
				Console.WriteLine($"Parsing file: {_sourceFilePath}");

				// Parse the source code
				var cSharpSyntaxTree = CSharpSyntaxTree.ParseText(_sourceCodeText);
				var root = cSharpSyntaxTree.GetCompilationUnitRoot();

				var syntaxTree = new SyntaxTree
				{
					SourceFilePath = _sourceFilePath,
					TotalNodesAndTokensCount = root.DescendantNodesAndTokensAndSelf().Count(),
					Root = SerializeSyntaxNodeOrToken(root)
				};

				// Ensure output directory exists
				var outputDirectory = Path.GetDirectoryName(_outputFilePath);
				if (!string.IsNullOrEmpty(outputDirectory))
				{
					Directory.CreateDirectory(outputDirectory);
				}
				using (var fileStream = new FileStream(_outputFilePath, FileMode.Create, FileAccess.Write, FileShare.None, bufferSize: 65536))
				{
					syntaxTree.WriteTo(fileStream);
				}

				var fileInfo = new FileInfo(_outputFilePath);
				Console.WriteLine($"AST serialized to Protobuf binary format: {_outputFilePath}");
				Console.WriteLine($"Serialized {fileInfo.Length} bytes");

				Console.WriteLine($"Total nodes in tree: {syntaxTree.TotalNodesAndTokensCount}");

				// Show any diagnostics
				var diagnostics = cSharpSyntaxTree.GetDiagnostics();
				if (diagnostics.Any())
				{
					Console.WriteLine($"\nWarnings/Errors: {diagnostics.Count()}");
					foreach (var diagnostic in diagnostics)
					{
						Console.WriteLine($"  {diagnostic.Severity}: {diagnostic.GetMessage()}");
					}
				}

				return 0;
			}
			catch (Exception ex)
			{
				Console.Error.WriteLine("=== AST SERIALIZATION ERROR ===");
				Console.Error.WriteLine($"File: {_sourceFilePath}");
				Console.Error.WriteLine($"Exception Type: {ex.GetType().FullName}");
				Console.Error.WriteLine($"Message: {ex.Message}");
				Console.Error.WriteLine($"\nStack Trace:\n{ex.StackTrace}");

				if (ex.InnerException != null)
				{
					Console.Error.WriteLine($"\n=== INNER EXCEPTION ===");
					Console.Error.WriteLine($"Type: {ex.InnerException.GetType().FullName}");
					Console.Error.WriteLine($"Message: {ex.InnerException.Message}");
					Console.Error.WriteLine($"Stack Trace:\n{ex.InnerException.StackTrace}");
				}

				return 1;
			}
		}

		private SyntaxElement SerializeSyntaxNodeOrToken(SyntaxNodeOrToken nodeOrToken)
		{
			var nodeType = nodeOrToken.IsToken ? nodeOrToken.AsToken().GetType()
				: nodeOrToken.IsNode ? nodeOrToken.AsNode()?.GetType() : nodeOrToken.GetType();
			var element = new SyntaxElement
			{
				Id = _currentId++,
				Kind = nodeOrToken.Kind().ToString(),
				TypeName = nodeType?.FullName ?? nodeType?.Name,
				Location = SerializeLocation(nodeOrToken.Span)
			};

			foreach (var trivia in nodeOrToken.GetLeadingTrivia())
			{
				element.LeadingTrivia.Add(SerializeSyntaxTrivia(trivia));
			}

			foreach (var trivia in nodeOrToken.GetTrailingTrivia())
			{
				element.TrailingTrivia.Add(SerializeSyntaxTrivia(trivia));
			}

			if (nodeOrToken.IsNode)
			{
				var node = new Node();
				foreach (var child in nodeOrToken.ChildNodesAndTokens())
				{
					node.Children.Add(SerializeSyntaxNodeOrToken(child));
				}
				element.Node = node;
			}
			else if (nodeOrToken.IsToken)
			{
				var token = new Token
				{
					Text = nodeOrToken.AsToken().ValueText
				};
				element.Token = token;
			}

			return element;
		}


		private Trivia SerializeSyntaxTrivia(SyntaxTrivia trivia)
		{
			return new Trivia
			{
				Kind = trivia.Kind().ToString(),
				Text = trivia.ToString(),
				Location = SerializeLocation(trivia.Span)
			};
		}

		private Location SerializeLocation(TextSpan span)
		{
			int startLine = GetLineNumber(span.Start);
			int endLine = GetLineNumber(span.End);
			return new Location
			{
				SpanStart = span.Start,
				SpanLength = span.Length,
				StartLine = startLine,
				EndLine = endLine
			};
		}

		private static int[] BuildLineStartPositions(string sourceCode)
		{
			var positions = new List<int> { 0 };
			for (int i = 0; i < sourceCode.Length; i++)
			{
				if (sourceCode[i] == '\n')
				{
					positions.Add(i + 1);
				}
			}
			return positions.ToArray();
		}

		private int GetLineNumber(int position)
		{
			// Binary search to find which line this position is on
			var lineIndex = Array.BinarySearch(_lineStartPositions, position);
			if (lineIndex < 0)
			{
				lineIndex = ~lineIndex - 1;
			}
			return lineIndex + 1;
		}
	}
}
