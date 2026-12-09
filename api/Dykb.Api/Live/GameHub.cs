using Dykb.Api.Dtos;
using Dykb.Api.Infrastructure;
using Microsoft.AspNetCore.SignalR;

namespace Dykb.Api.Live;

/// <summary>
/// The live connection for head-to-head games, at /hubs/game. Players call these methods; the
/// server pushes back the messages named in <see cref="LiveEvents"/>. A rule broken (wrong code,
/// room full, not the host) comes back to the caller as a <see cref="HubException"/> with a
/// message to show.
/// </summary>
public class GameHub(RoomManager rooms) : Hub
{
    private int UserId => Context.User!.GetUserId();

    public Task<RoomDto> CreateRoom(int categoryId) => rooms.CreateAsync(UserId, Context.ConnectionId, categoryId);

    public Task<RoomDto> JoinRoom(string code) => rooms.JoinAsync(UserId, Context.ConnectionId, code);

    public Task<RoomDto> ChangeCategory(int categoryId) => rooms.ChangeCategoryAsync(UserId, categoryId);

    public Task KickPlayer(int userId) => rooms.KickAsync(UserId, userId);

    public Task StartGame() => rooms.StartAsync(UserId);

    public Task Answer(int questionNumber, int selectedIndex) => rooms.AnswerAsync(UserId, questionNumber, selectedIndex);

    public Task LeaveRoom() => rooms.LeaveAsync(UserId);

    public override async Task OnDisconnectedAsync(Exception? exception)
    {
        await rooms.DisconnectedAsync(Context.ConnectionId);
        await base.OnDisconnectedAsync(exception);
    }
}
