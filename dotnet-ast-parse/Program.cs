using System.CommandLine;

namespace Veracode.DotNet.Ast.Parse;

class Program
{
	static int Main(string[] args)
	{
		var rootCommand = new RootCommand("A Roslyn-based C# AST parser")
		{
			new AstCommand()
		};

		return rootCommand.Parse(args).Invoke();
	}
}
