using System.CommandLine;

namespace Veracode.DotNet.Ast.View;

class Program
{
	[STAThread]
	static int Main(string[] args)
	{
		var rootCommand = new RootCommand("A Roslyn-based C# AST deserializer")
		{
			new DeserializeCommand()
		};

		return rootCommand.Parse(args).Invoke();
	}
}
