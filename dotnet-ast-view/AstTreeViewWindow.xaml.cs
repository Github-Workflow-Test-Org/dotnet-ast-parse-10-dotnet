using System.Windows;
using System.Windows.Controls;

namespace Veracode.DotNet.Ast.View;

public partial class AstTreeViewWindow : Window
{
	public AstTreeViewWindow()
	{
		InitializeComponent();
	}

	public void LoadSyntaxTree(SyntaxTree syntaxTree)
	{
		Title = $"AST Viewer - {syntaxTree.SourceFilePath}";
		TreeView.Items.Clear();

		if (syntaxTree.Root != null)
		{
			var rootItem = CreateTreeViewItem(syntaxTree.Root);
			TreeView.Items.Add(rootItem);
		}

		InfoLabel.Text = $"Total nodes: {syntaxTree.TotalNodesAndTokensCount}";
	}

	private TreeViewItem CreateTreeViewItem(SyntaxElement element)
	{
		var item = new TreeViewItem();

		// Create header with element info
		var header = new StackPanel { Orientation = Orientation.Horizontal };

		var kindLabel = new TextBlock
		{
			Text = $"[{element.Kind}]",
			Foreground = System.Windows.Media.Brushes.Blue,
			Margin = new Thickness(0, 0, 5, 0)
		};
		header.Children.Add(kindLabel);

		var typeLabel = new TextBlock
		{
			Text = element.TypeName ?? "Unknown",
			Foreground = System.Windows.Media.Brushes.DarkGreen,
			Margin = new Thickness(0, 0, 5, 0)
		};
		header.Children.Add(typeLabel);

		var lineRange = element.Location.StartLine == element.Location.EndLine
			? $"Line {element.Location.StartLine}"
			: $"Lines {element.Location.StartLine}-{element.Location.EndLine}";
		var spanLabel = new TextBlock
		{
			Text = $"{lineRange} ({element.Location.SpanStart}..{element.Location.SpanStart + element.Location.SpanLength})",
			Foreground = System.Windows.Media.Brushes.Gray,
			FontSize = 10
		};
		header.Children.Add(spanLabel);

		item.Header = header;
		item.Tag = element;

		// Add leading trivia
		if (element.LeadingTrivia.Count > 0)
		{
			var triviaItem = new TreeViewItem
			{
				Header = $"Leading Trivia ({element.LeadingTrivia.Count})",
				Foreground = System.Windows.Media.Brushes.Orange
			};
			foreach (var trivia in element.LeadingTrivia)
			{
				var triviaLineRange = trivia.Location.StartLine == trivia.Location.EndLine
					? $"Line {trivia.Location.StartLine}"
					: $"Lines {trivia.Location.StartLine}-{trivia.Location.EndLine}";
				var triviaChild = new TreeViewItem
				{
					Header = $"{trivia.Kind}: \"{EscapeString(trivia.Text)}\" {triviaLineRange} ({trivia.Location.SpanStart}..{trivia.Location.SpanStart + trivia.Location.SpanLength})"
				};
				triviaItem.Items.Add(triviaChild);
			}
			item.Items.Add(triviaItem);
		}

		// Add element content (Node or Token)
		if (element.ElementCase == SyntaxElement.ElementOneofCase.Node)
		{
			foreach (var child in element.Node.Children)
			{
				item.Items.Add(CreateTreeViewItem(child));
			}
		}
		else if (element.ElementCase == SyntaxElement.ElementOneofCase.Token)
		{
			var tokenItem = new TreeViewItem
			{
				Header = $"Token: \"{EscapeString(element.Token.Text)}\"",
				Foreground = System.Windows.Media.Brushes.Purple
			};
			item.Items.Add(tokenItem);
		}

		// Add trailing trivia
		if (element.TrailingTrivia.Count > 0)
		{
			var triviaItem = new TreeViewItem
			{
				Header = $"Trailing Trivia ({element.TrailingTrivia.Count})",
				Foreground = System.Windows.Media.Brushes.Orange
			};
			foreach (var trivia in element.TrailingTrivia)
			{
				var triviaLineRange = trivia.Location.StartLine == trivia.Location.EndLine
					? $"Line {trivia.Location.StartLine}"
					: $"Lines {trivia.Location.StartLine}-{trivia.Location.EndLine}";
				var triviaChild = new TreeViewItem
				{
					Header = $"{trivia.Kind}: \"{EscapeString(trivia.Text)}\" {triviaLineRange} ({trivia.Location.SpanStart}..{trivia.Location.SpanStart + trivia.Location.SpanLength})"
				};
				triviaItem.Items.Add(triviaChild);
			}
			item.Items.Add(triviaItem);
		}

		return item;
	}

	private static string EscapeString(string? str)
	{
		if (str == null) return "";
		return str.Replace("\\", "\\\\")
				  .Replace("\n", "\\n")
				  .Replace("\r", "\\r")
				  .Replace("\t", "\\t")
				  .Replace("\"", "\\\"");
	}
}