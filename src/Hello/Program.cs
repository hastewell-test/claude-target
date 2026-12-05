using System;

Console.WriteLine(Greeting.For("Hastewell"));

static class Greeting
{
    public static string For(string name) => $"Hello, {name}!";
}
