import { BaseTimeStampEntity } from 'src/utils/config/database/base-entity';
import { Column, Entity, JoinTable, ManyToMany } from 'typeorm';
import { MovieEntity } from './movie.entity';
import { ShowtimeEntity } from './showtime.entity';

@Entity('format')
export class FormatEntity extends BaseTimeStampEntity {
  @Column({ type: 'varchar', length: 100 })
  format_name: string;

  @Column({ type: 'text' })
  description: string;

  @Column({ type: 'decimal', precision: 12, scale: 2, default: 0 })
  surcharge: number;

  @Column({ type: 'boolean', default: true })
  is_active: boolean;

  @ManyToMany(() => MovieEntity, (movie) => movie.formats)
  @JoinTable({
    name: 'movie_format',
    joinColumn: { name: 'format_id' },
    inverseJoinColumn: { name: 'movie_id' },
  })
  movies: MovieEntity[];

  @ManyToMany(() => ShowtimeEntity, (showtime) => showtime.formats)
  showtimes: ShowtimeEntity[];
}
