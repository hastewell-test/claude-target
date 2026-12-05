using System;

Console.WriteLine(Greeting.For("world"));

static class Greeting
{
    public static string For(string name) => $"Hello, {name}!";
}
