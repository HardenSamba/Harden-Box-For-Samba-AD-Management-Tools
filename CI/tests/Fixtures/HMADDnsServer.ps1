<#
    A DNS server and a few ports for the tests of the locator (HMADLocator.ps1), on 127.0.0.1:
    nothing leaves the computer.

    Dot-sourced in InModuleScope HMAD. New-TestDnsServer starts one (Dispose ends it); its
    Say(name, protocol, message, wrongId) gives what it answers to a name, with the number of the query
    or another one; a name it was told nothing of is not answered. Queries has what it was asked.
    HmadTestRootDse is a domain controller that accepts an anonymous bind and says its dnsHostName only.
#>

if (-not ('HmadTestDnsServer' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;

public sealed class HmadTestDnsServer : IDisposable
{
    sealed class Reply { public byte[] Message; public bool WrongId; }
    readonly UdpClient udp;
    readonly TcpListener tcp;
    readonly ConcurrentDictionary<string, List<Reply>> replies = new ConcurrentDictionary<string, List<Reply>>(StringComparer.OrdinalIgnoreCase);
    public ConcurrentQueue<string> Queries = new ConcurrentQueue<string>();
    public IPEndPoint EndPoint;

    public HmadTestDnsServer()
    {
        // The same port for both protocols.
        for (int i = 0; ; i++)
        {
            tcp = new TcpListener(IPAddress.Loopback, 0);
            tcp.Start();
            EndPoint = (IPEndPoint)tcp.LocalEndpoint;
            try { udp = new UdpClient(EndPoint); break; } catch (SocketException) { tcp.Stop(); if (i > 20) throw; }
        }
        Task.Run(ServeUdp);
        Task.Run(ServeTcp);
    }

    public void Say(string name, string protocol, byte[] message, bool wrongId)
    {
        replies.GetOrAdd(protocol + " " + name, _ => new List<Reply>()).Add(new Reply { Message = message, WrongId = wrongId });
    }

    static string NameOf(byte[] query)
    {
        var text = new StringBuilder();
        for (int i = 12; query[i] != 0; i += query[i] + 1) { if (text.Length > 0) text.Append('.'); text.Append(Encoding.ASCII.GetString(query, i + 1, query[i])); }
        return text.ToString();
    }

    IEnumerable<byte[]> Answer(string protocol, byte[] query)
    {
        string key = protocol + " " + NameOf(query);
        Queries.Enqueue(key);
        List<Reply> list;
        if (!replies.TryGetValue(key, out list)) yield break;
        foreach (Reply reply in list)
        {
            var copy = (byte[])reply.Message.Clone();
            copy[0] = query[0];
            copy[1] = reply.WrongId ? (byte)(query[1] ^ 0x55) : query[1];
            yield return copy;
        }
    }

    async Task ServeUdp()
    {
        try
        {
            while (true)
            {
                UdpReceiveResult query = await udp.ReceiveAsync();
                foreach (byte[] answer in Answer("udp", query.Buffer)) await udp.SendAsync(answer, answer.Length, query.RemoteEndPoint);
            }
        }
        catch (Exception) { }
    }

    async Task ServeTcp()
    {
        try
        {
            while (true)
            {
                using (TcpClient client = await tcp.AcceptTcpClientAsync())
                {
                    NetworkStream stream = client.GetStream();
                    var head = new byte[2];
                    await stream.ReadExactlyAsync(head);
                    var query = new byte[head[0] << 8 | head[1]];
                    await stream.ReadExactlyAsync(query);
                    foreach (byte[] answer in Answer("tcp", query))
                    {
                        // In two times: what a client reads is not cut as what was written.
                        await stream.WriteAsync(new byte[] { (byte)(answer.Length >> 8) });
                        await stream.FlushAsync();
                        await Task.Delay(20);
                        var rest = new byte[answer.Length + 1];
                        rest[0] = (byte)answer.Length;
                        answer.CopyTo(rest, 1);
                        await stream.WriteAsync(rest);
                    }
                }
            }
        }
        catch (Exception) { }
    }

    public void Dispose() { udp.Dispose(); tcp.Stop(); }
}

public sealed class HmadTestRootDse : IDisposable
{
    readonly TcpListener listener = new TcpListener(IPAddress.Loopback, 0);
    readonly byte[] name;
    public int Port;
    public ConcurrentQueue<byte> Operations = new ConcurrentQueue<byte>();

    public HmadTestRootDse(string hostName)
    {
        name = Encoding.ASCII.GetBytes(hostName);
        listener.Start();
        Port = ((IPEndPoint)listener.LocalEndpoint).Port;
        Task.Run(Serve);
    }

    // A BER value: its tag, its length (below 128), its content.
    static byte[] Value(byte tag, params byte[][] content)
    {
        var bytes = new List<byte>();
        foreach (byte[] each in content) bytes.AddRange(each);
        bytes.Insert(0, (byte)bytes.Count);
        bytes.Insert(0, tag);
        return bytes.ToArray();
    }

    async Task Serve()
    {
        while (true)
        {
            TcpClient client;
            try { client = await listener.AcceptTcpClientAsync(); } catch (Exception) { return; }
            try
            {
                using (client)
                {
                    NetworkStream stream = client.GetStream();
                    var head = new byte[2];
                    while (true)
                    {
                        await stream.ReadExactlyAsync(head);
                        int length = head[1];
                        if (length > 127) { var more = new byte[length & 0x7F]; await stream.ReadExactlyAsync(more); length = 0; foreach (byte each in more) length = length << 8 | each; }
                        var message = new byte[length];
                        await stream.ReadExactlyAsync(message);
                        byte[] id = new ArraySegment<byte>(message, 0, 2 + message[1]).ToArray();
                        byte operation = message[id.Length];
                        Operations.Enqueue(operation);
                        // The result 0, without a name nor a message
                        byte[] done = { 0x0A, 1, 0, 4, 0, 4, 0 };
                        if (operation == 0x60) await stream.WriteAsync(Value(0x30, id, Value(0x61, done)));
                        else if (operation == 0x63)
                        {
                            byte[] attribute = Value(0x30, Value(4, Encoding.ASCII.GetBytes("dnsHostName")), Value(0x31, Value(4, name)));
                            await stream.WriteAsync(Value(0x30, id, Value(0x64, Value(4), Value(0x30, attribute))));
                            await stream.WriteAsync(Value(0x30, id, Value(0x65, done)));
                        }
                        else break;
                    }
                }
            }
            catch (Exception) { }
        }
    }

    public void Dispose() { listener.Stop(); }
}
'@
}

function New-TestDnsServer { [HmadTestDnsServer]::new() }

function ConvertTo-TestDnsName {
    param([string]$Name)
    $Bytes = [System.Collections.Generic.List[byte]]::new()
    foreach ($Label in @($Name.Split('.') | Where-Object { $_ })) { $Bytes.Add([byte]$Label.Length); $Bytes.AddRange([System.Text.Encoding]::ASCII.GetBytes($Label)) }
    $Bytes.Add(0)
    , $Bytes.ToArray()
}

function ConvertTo-TestDnsNumber { param([int]$Value) , [byte[]]@(($Value -shr 8), ($Value -band 0xFF)) }

# A SRV record of the name asked (a pointer to the question): 'priority weight port target'.
function New-TestDnsRecord {
    param([string]$Text, [byte[]]$Owner = @(0xC0, 12), [byte[]]$Target)
    $Priority, $Weight, $Port, $Name = $Text -split ' '
    if (-not $Target) { $Target = ConvertTo-TestDnsName $Name }
    $Data = (ConvertTo-TestDnsNumber $Priority) + (ConvertTo-TestDnsNumber $Weight) + (ConvertTo-TestDnsNumber $Port) + $Target
    , [byte[]]($Owner + [byte[]]@(0, 33, 0, 1, 0, 0, 2, 88) + (ConvertTo-TestDnsNumber $Data.Length) + $Data)
}

# An answer to the question $Name: its records (bytes), its code, truncated or not.
function New-TestDnsMessage {
    param([string]$Name, [object[]]$Record = @(), [int]$Code, [switch]$Truncated, [int]$Count = -1)
    $Flags = 0x81 -bor $(if ($Truncated) { 2 } else { 0 })
    if ($Count -lt 0) { $Count = $Record.Count }
    $Bytes = [System.Collections.Generic.List[byte]]::new([byte[]](@(0, 0, $Flags, (0x80 -bor $Code), 0, 1) + (ConvertTo-TestDnsNumber $Count) + @(0, 0, 0, 0)))
    $Bytes.AddRange((ConvertTo-TestDnsName $Name))
    $Bytes.AddRange([byte[]]@(0, 33, 0, 1))
    foreach ($Each in $Record) { $Bytes.AddRange([byte[]]$Each) }
    , $Bytes.ToArray()
}

# The usual answer over UDP: SRV records by their text.
function Add-TestDnsAnswer {
    param($Server, [string]$Name, [string[]]$Record = @(), [int]$Code)
    $Server.Say($Name, 'udp', (New-TestDnsMessage -Name $Name -Code $Code -Record @(foreach ($Each in $Record) { , (New-TestDnsRecord $Each) })), $false)
}
