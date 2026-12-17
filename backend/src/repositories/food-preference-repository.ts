import type { RowDataPacket } from 'mysql2';

import { pool } from '../database/pool.js';

/** Perfil alimentario del usuario, en el orden en que lo guardó. */
export async function find(userId: number): Promise<string[]> {
  const [rows] = await pool.execute<RowDataPacket[]>(
    'SELECT label FROM user_food_preferences WHERE user_id = ? ORDER BY preference_id',
    [userId],
  );
  return rows.map((row) => String(row.label));
}

/** Reemplaza el perfil completo: lo que no viene en la lista se borra. */
export async function replace(userId: number, labels: string[]): Promise<void> {
  const connection = await pool.getConnection();
  try {
    await connection.beginTransaction();
    await connection.execute('DELETE FROM user_food_preferences WHERE user_id = ?', [userId]);
    if (labels.length > 0) {
      await connection.query(
        'INSERT INTO user_food_preferences (user_id, label) VALUES ?',
        [labels.map((label) => [userId, label])],
      );
    }
    await connection.commit();
  } catch (error) {
    await connection.rollback();
    throw error;
  } finally {
    connection.release();
  }
}
