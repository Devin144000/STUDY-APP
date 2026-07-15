import { useEffect, useState } from "react";
import { api } from "@/lib/api";
import type { UserResponse } from "stream-chat";

const useStreamUsers = (_client: unknown, _userId: string) => {
  const [users, setUsers] = useState<UserResponse[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const fetchUsers = async () => {
      setLoading(true);
      try {
        const data = await api.get<any[]>("/users/explore");
        setUsers(data as unknown as UserResponse[]);
      } catch (error) {
        console.error("Failed to fetch users:", error);
      } finally {
        setLoading(false);
      }
    };

    fetchUsers();
  }, []);

  return { users, loading };
};

export default useStreamUsers;
