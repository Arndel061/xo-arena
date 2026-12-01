export type Mark = 'X' | 'O' | null;
export type Board = Mark[];
export const WINS = [[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]];
export function winner(board: Board): Mark { for (const [a,b,c] of WINS) if (board[a] && board[a] === board[b] && board[b] === board[c]) return board[a]; return null; }
export function winningLine(board: Board) { return WINS.find(([a,b,c]) => board[a] && board[a] === board[b] && board[b] === board[c]) ?? []; }
export function outcome(board: Board): 'X'|'O'|'draw'|null { const w=winner(board); return w ?? (board.every(Boolean) ? 'draw' : null); }
// Full minimax search. With perfect play, neither side can force a loss.
export function bestMove(board: Board, ai: Mark='O'): number {
  const human: Mark = ai === 'O' ? 'X' : 'O';
  const score = (b: Board, turn: Mark, depth: number): number => {
    const w=winner(b); if (w===ai) return 10-depth; if (w===human) return depth-10; if (b.every(Boolean)) return 0;
    let best = turn===ai ? -Infinity : Infinity;
    for(let i=0;i<9;i++) if(!b[i]) { b[i]=turn; const v=score(b,turn===ai?human:ai,depth+1); b[i]=null; best=turn===ai?Math.max(best,v):Math.min(best,v); }
    return best;
  };
  let best=-Infinity, choice=-1;
  for(let i=0;i<9;i++) if(!board[i]) { const b=[...board]; b[i]=ai; const v=score(b,human,0); if(v>best){best=v;choice=i;} }
  return choice;
}
